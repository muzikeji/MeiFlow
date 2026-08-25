#import "MFScenePresenterOwnerObserver.h"

#import <CoreGraphics/CoreGraphics.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <stdlib.h>
#import <string.h>

#if __has_include(<substrate.h>)
#import <substrate.h>
#else
extern void MSHookMessageEx(Class _class,
                            SEL message,
                            IMP hook,
                            IMP _Nullable * _Nullable old);
#endif

static NSString *const MFScenePresenterOwnerClassName =
    @"_UIScenePresenterOwner";
static NSString *const MFScenePresenterOwnerSetterName =
    @"_setActivePrioritizedPresenter:";
static NSString *const MFScenePresenterOwnerActiveGetterName =
    @"_activePrioritizedPresenter";
static const char *const MFScenePresenterOwnerExpectedSetterTypes =
    "v24@0:8@16";
static const char *const MFScenePresenterOwnerExpectedActiveGetterTypes =
    "@16@0:8";
static const NSUInteger MFScenePresenterOwnerHistoryLimit = 32;
static const NSUInteger MFScenePresenterOwnerTargetDiagnosticsLimit = 64;

typedef void (*MFScenePresenterOwnerSetterImplementation)(
    id owner,
    SEL selector,
    id newPresenter
);

static __weak MFScenePresenterOwnerObserver *
    MFScenePresenterOwnerObserverInstance = nil;
static _Thread_local NSUInteger MFScenePresenterOwnerHookDepth = 0;
static _Thread_local void *MFScenePresenterOwnerOutermostOwnerToken = NULL;
static _Thread_local void *MFScenePresenterOwnerOutermostPresenterToken = NULL;
static _Thread_local void *MFScenePresenterOwnerOutermostTargetClass = NULL;
static _Thread_local BOOL MFScenePresenterOwnerOutermostContinuityUnsafe = NO;

@interface MFScenePresenterOwnerHookTarget : NSObject

@property (nonatomic, assign) Class targetClass;
@property (nonatomic, copy) NSString *className;
@property (nonatomic, copy) NSString *relationship;
@property (nonatomic, assign)
    MFScenePresenterOwnerSetterImplementation originalSetter;
@property (nonatomic, assign) IMP hookImplementation;

@end

@implementation MFScenePresenterOwnerHookTarget
@end

@interface MFScenePresenterOwnerWeakBox : NSObject
@property (nonatomic, weak, nullable) id object;
@end

@implementation MFScenePresenterOwnerWeakBox
@end

@interface MFScenePresenterOwnerShadowState : NSObject

@property (nonatomic, weak, nullable) id lastPresenter;
@property (nonatomic, assign) BOOL known;
@property (nonatomic, assign) BOOL continuityValid;
@property (nonatomic, assign) NSUInteger sequence;
@property (nonatomic, strong, nullable) id epochObject;
@property (nonatomic, strong, nullable) id capabilityObject;
@property (nonatomic, weak, nullable) id capabilityPreviousPresenter;
@property (nonatomic, weak, nullable) id capabilityNewPresenter;
@property (nonatomic, assign) NSUInteger capabilitySequence;
@property (nonatomic, assign) Class capabilityHookTargetClass;
@property (nonatomic, assign) IMP capabilityHookImplementation;

@end

@implementation MFScenePresenterOwnerShadowState
@end

static char MFScenePresenterOwnerUnqualifiedType(const char *type) {
    if (type == NULL) {
        return '\0';
    }
    while (*type == 'r' || *type == 'n' || *type == 'N' ||
           *type == 'o' || *type == 'O' || *type == 'R' ||
           *type == 'V') {
        type += 1;
    }
    return *type;
}

static NSString *MFScenePresenterOwnerMethodTypes(Method method) {
    const char *types = method == NULL ? NULL :
        method_getTypeEncoding(method);
    return types == NULL ? @"" : [NSString stringWithUTF8String:types];
}

static Method MFScenePresenterOwnerDirectInstanceMethod(Class candidate,
                                                         SEL selector) {
    if (candidate == Nil || selector == NULL) {
        return NULL;
    }
    unsigned int methodCount = 0;
    Method *methods = class_copyMethodList(candidate, &methodCount);
    Method directMethod = NULL;
    for (unsigned int index = 0; index < methodCount; index += 1) {
        Method method = methods[index];
        if (method_getName(method) == selector) {
            directMethod = method;
            break;
        }
    }
    free(methods);
    return directMethod;
}

static BOOL MFScenePresenterOwnerClassIsSubclassOfClass(Class candidate,
                                                         Class ancestor) {
    if (candidate == Nil || ancestor == Nil) {
        return NO;
    }
    for (Class current = candidate; current != Nil;
         current = class_getSuperclass(current)) {
        if (current == ancestor) {
            return YES;
        }
    }
    return NO;
}

static NSString *MFScenePresenterOwnerClassRelationship(Class candidate,
                                                         Class ownerClass) {
    if (candidate != Nil && candidate == ownerClass) {
        return @"owner-base";
    }
    if (MFScenePresenterOwnerClassIsSubclassOfClass(candidate, ownerClass)) {
        return @"owner-subclass";
    }
    return @"exact-selector-contract-fallback";
}

static NSString *MFScenePresenterOwnerImplementationSource(
        Method directMethod,
        Method effectiveMethod) {
    if (directMethod != NULL) {
        return @"direct";
    }
    return effectiveMethod == NULL ? @"missing" : @"inherited";
}

static NSDictionary<NSString *, NSNumber *> *
MFScenePresenterOwnerSetterContractDetails(Method method) {
    const char *types = method == NULL ? NULL :
        method_getTypeEncoding(method);
    BOOL methodPresent = method != NULL;
    BOOL argumentCountMatches = methodPresent &&
        method_getNumberOfArguments(method) == 3;

    BOOL returnIsVoid = NO;
    BOOL selfIsObject = NO;
    BOOL commandIsSelector = NO;
    BOOL presenterIsObject = NO;
    if (methodPresent) {
        char *returnType = method_copyReturnType(method);
        returnIsVoid = MFScenePresenterOwnerUnqualifiedType(returnType) == 'v';
        free(returnType);
    }
    if (argumentCountMatches) {
        char *selfType = method_copyArgumentType(method, 0);
        char *commandType = method_copyArgumentType(method, 1);
        char *presenterType = method_copyArgumentType(method, 2);
        selfIsObject = MFScenePresenterOwnerUnqualifiedType(selfType) == '@';
        commandIsSelector =
            MFScenePresenterOwnerUnqualifiedType(commandType) == ':';
        presenterIsObject =
            MFScenePresenterOwnerUnqualifiedType(presenterType) == '@';
        free(selfType);
        free(commandType);
        free(presenterType);
    }
    BOOL fullTypesMatch = types != NULL &&
        strcmp(types, MFScenePresenterOwnerExpectedSetterTypes) == 0;
    return @{
        @"methodPresent": @(methodPresent),
        @"argumentCountMatches": @(argumentCountMatches),
        @"returnIsVoid": @(returnIsVoid),
        @"selfIsObject": @(selfIsObject),
        @"commandIsSelector": @(commandIsSelector),
        @"presenterIsObject": @(presenterIsObject),
        @"fullTypesMatch": @(fullTypesMatch)
    };
}

static BOOL MFScenePresenterOwnerSetterContract(Method method) {
    NSDictionary<NSString *, NSNumber *> *details =
        MFScenePresenterOwnerSetterContractDetails(method);
    for (NSNumber *value in details.allValues) {
        if (!value.boolValue) {
            return NO;
        }
    }
    return YES;
}

#if defined(MF_SCENE_PRESENTER_OWNER_OBSERVER_ENABLE_TEST_API)
BOOL MFScenePresenterOwnerSetterContractForTesting(Method method) {
    return MFScenePresenterOwnerSetterContract(method);
}
#endif

static BOOL MFScenePresenterOwnerObjectGetterContract(Method method) {
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    char *selfType = method_copyArgumentType(method, 0);
    char *commandType = method_copyArgumentType(method, 1);
    BOOL safe = MFScenePresenterOwnerUnqualifiedType(returnType) == '@' &&
        MFScenePresenterOwnerUnqualifiedType(selfType) == '@' &&
        MFScenePresenterOwnerUnqualifiedType(commandType) == ':';
    free(returnType);
    free(selfType);
    free(commandType);
    return safe;
}

static BOOL MFScenePresenterOwnerActiveGetterContract(Method method) {
    const char *types = method == NULL ? NULL :
        method_getTypeEncoding(method);
    return method != NULL && types != NULL &&
        method_getNumberOfArguments(method) == 2 &&
        strcmp(types, MFScenePresenterOwnerExpectedActiveGetterTypes) == 0;
}

#if defined(MF_SCENE_PRESENTER_OWNER_OBSERVER_ENABLE_TEST_API)
BOOL MFScenePresenterOwnerActiveGetterContractForTesting(Method method) {
    return MFScenePresenterOwnerActiveGetterContract(method);
}
#endif

static id MFScenePresenterOwnerObjectGetter(id object,
                                             NSString *selectorName,
                                             NSString **typesOut) {
    if (typesOut != NULL) {
        *typesOut = @"";
    }
    if (object == nil || selectorName.length == 0) {
        return nil;
    }
    SEL selector = NSSelectorFromString(selectorName);
    Method method = class_getInstanceMethod([object class], selector);
    if (typesOut != NULL) {
        *typesOut = MFScenePresenterOwnerMethodTypes(method);
    }
    if (!MFScenePresenterOwnerObjectGetterContract(method)) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        return sendObject(object, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static NSString *MFScenePresenterOwnerObjectToken(id object) {
    return object == nil ? @"" :
        [NSString stringWithFormat:@"%p", (__bridge void *)object];
}

static NSString *MFScenePresenterOwnerClassToken(id object) {
    return object == nil ? @"" : NSStringFromClass([object class]);
}

static NSString *MFScenePresenterOwnerRuntimeClassToken(id object) {
    Class runtimeClass = object == nil ? Nil : object_getClass(object);
    return runtimeClass == Nil ? @"" : NSStringFromClass(runtimeClass);
}

static NSString *MFScenePresenterOwnerRectGetter(id object,
                                                  NSString *selectorName,
                                                  NSString **typesOut) {
    if (typesOut != NULL) {
        *typesOut = @"";
    }
    if (object == nil || selectorName.length == 0) {
        return @"";
    }
    SEL selector = NSSelectorFromString(selectorName);
    Method method = class_getInstanceMethod([object class], selector);
    NSString *types = MFScenePresenterOwnerMethodTypes(method);
    if (typesOut != NULL) {
        *typesOut = types;
    }
    char *returnType = method == NULL ? NULL : method_copyReturnType(method);
    BOOL safe = method != NULL && method_getNumberOfArguments(method) == 2 &&
        returnType != NULL && strstr(returnType, "CGRect") != NULL;
    free(returnType);
    if (!safe) {
        return @"";
    }
    @try {
        CGRect (*sendRect)(id, SEL) = (void *)objc_msgSend;
        CGRect value = sendRect(object, selector);
        return [NSString stringWithFormat:
            @"{{%.3f,%.3f},{%.3f,%.3f}}",
            value.origin.x, value.origin.y,
            value.size.width, value.size.height];
    } @catch (__unused NSException *exception) {
        return @"";
    }
}

static NSString *MFScenePresenterOwnerAffineTransformGetter(
    id object,
    NSString *selectorName,
    NSString **typesOut
) {
    if (typesOut != NULL) {
        *typesOut = @"";
    }
    if (object == nil || selectorName.length == 0) {
        return @"";
    }
    SEL selector = NSSelectorFromString(selectorName);
    Method method = class_getInstanceMethod([object class], selector);
    NSString *types = MFScenePresenterOwnerMethodTypes(method);
    if (typesOut != NULL) {
        *typesOut = types;
    }
    char *returnType = method == NULL ? NULL : method_copyReturnType(method);
    BOOL safe = method != NULL && method_getNumberOfArguments(method) == 2 &&
        returnType != NULL && strstr(returnType, "CGAffineTransform") != NULL;
    free(returnType);
    if (!safe) {
        return @"";
    }
    @try {
        CGAffineTransform (*sendTransform)(id, SEL) =
            (void *)objc_msgSend;
        CGAffineTransform value = sendTransform(object, selector);
        return [NSString stringWithFormat:
            @"[%.6f,%.6f,%.6f,%.6f,%.6f,%.6f]",
            value.a, value.b, value.c, value.d, value.tx, value.ty];
    } @catch (__unused NSException *exception) {
        return @"";
    }
}

static BOOL MFScenePresenterOwnerClassNameContains(
    id object,
    NSArray<NSString *> *fragments
) {
    NSString *className = MFScenePresenterOwnerClassToken(object);
    for (NSString *fragment in fragments) {
        if ([className rangeOfString:fragment
                             options:NSCaseInsensitiveSearch].location !=
                NSNotFound) {
            return YES;
        }
    }
    return NO;
}

static NSDictionary<NSString *, id> *
MFScenePresenterOwnerViewEvidenceV148(id rootView) {
    if (rootView == nil) {
        return @{
            @"available": @NO,
            @"viewCount": @0,
            @"layerCount": @0,
            @"candidateViewClasses": @[],
            @"candidateLayerClasses": @[],
            @"contentsLayerCount": @0
        };
    }
    static NSUInteger const maximumViews = 64;
    static NSUInteger const maximumLayers = 128;
    NSArray<NSString *> *viewFragments = @[
        @"ApplicationSceneView", @"DeviceApplicationSceneView",
        @"Remote", @"LayerHost", @"Context", @"IOSurface", @"Portal"
    ];
    NSArray<NSString *> *layerFragments = @[
        @"Remote", @"LayerHost", @"Context", @"IOSurface", @"Portal"
    ];
    NSMutableArray *pendingViews = [NSMutableArray arrayWithObject:rootView];
    NSMutableArray *pendingLayers = [NSMutableArray array];
    NSMutableArray<NSString *> *candidateViewClasses =
        [NSMutableArray array];
    NSMutableArray<NSString *> *candidateLayerClasses =
        [NSMutableArray array];
    NSUInteger viewCount = 0;
    NSUInteger layerCount = 0;
    NSUInteger contentsLayerCount = 0;
    id applicationSceneView = nil;
    id firstCandidateLayer = nil;
    while (pendingViews.count > 0 && viewCount < maximumViews) {
        id view = pendingViews.firstObject;
        [pendingViews removeObjectAtIndex:0];
        viewCount += 1;
        BOOL candidate = MFScenePresenterOwnerClassNameContains(
            view, viewFragments
        );
        if (candidate && candidateViewClasses.count < 12) {
            [candidateViewClasses addObject:
                MFScenePresenterOwnerClassToken(view)];
        }
        NSString *viewClass = MFScenePresenterOwnerClassToken(view);
        if (applicationSceneView == nil &&
            ([viewClass containsString:@"ApplicationSceneView"] ||
             [viewClass containsString:@"DeviceApplicationSceneView"])) {
            applicationSceneView = view;
        }
        id layer = MFScenePresenterOwnerObjectGetter(
            view, @"layer", NULL
        );
        if (layer != nil) {
            [pendingLayers addObject:layer];
        }
        id subviews = MFScenePresenterOwnerObjectGetter(
            view, @"subviews", NULL
        );
        if ([subviews isKindOfClass:NSArray.class]) {
            [pendingViews addObjectsFromArray:subviews];
        }
    }
    while (pendingLayers.count > 0 && layerCount < maximumLayers) {
        id layer = pendingLayers.firstObject;
        [pendingLayers removeObjectAtIndex:0];
        layerCount += 1;
        if (MFScenePresenterOwnerClassNameContains(layer, layerFragments) &&
            candidateLayerClasses.count < 12) {
            [candidateLayerClasses addObject:
                MFScenePresenterOwnerClassToken(layer)];
            if (firstCandidateLayer == nil) {
                firstCandidateLayer = layer;
            }
        }
        if (MFScenePresenterOwnerObjectGetter(
                layer, @"contents", NULL) != nil) {
            contentsLayerCount += 1;
        }
        id sublayers = MFScenePresenterOwnerObjectGetter(
            layer, @"sublayers", NULL
        );
        if ([sublayers isKindOfClass:NSArray.class]) {
            [pendingLayers addObjectsFromArray:sublayers];
        }
    }

    NSString *handleTypes = @"";
    id sceneHandle = MFScenePresenterOwnerObjectGetter(
        applicationSceneView, @"sceneHandle", &handleTypes
    );
    NSString *applicationHandleTypes = @"";
    id applicationSceneHandle = MFScenePresenterOwnerObjectGetter(
        applicationSceneView, @"applicationSceneHandle",
        &applicationHandleTypes
    );
    id exactHandle = sceneHandle ?: applicationSceneHandle;
    NSString *sceneIdentifierTypes = @"";
    id sceneIdentifierValue = MFScenePresenterOwnerObjectGetter(
        exactHandle, @"sceneIdentifier", &sceneIdentifierTypes
    );
    NSString *rootFrameTypes = @"";
    NSString *rootBoundsTypes = @"";
    NSString *applicationFrameTypes = @"";
    NSString *applicationBoundsTypes = @"";
    NSString *rootTransformTypes = @"";
    NSString *applicationTransformTypes = @"";
    NSString *rootLayerTransformTypes = @"";
    NSString *candidateLayerTransformTypes = @"";
    id rootWindow = MFScenePresenterOwnerObjectGetter(
        rootView, @"window", NULL
    );
    id applicationWindow = MFScenePresenterOwnerObjectGetter(
        applicationSceneView, @"window", NULL
    );
    id rootLayer = MFScenePresenterOwnerObjectGetter(
        rootView, @"layer", NULL
    );
    return @{
        @"available": @YES,
        @"rootViewToken": MFScenePresenterOwnerObjectToken(rootView),
        @"rootViewClass": MFScenePresenterOwnerClassToken(rootView),
        @"rootFrame": MFScenePresenterOwnerRectGetter(
            rootView, @"frame", &rootFrameTypes),
        @"rootFrameTypes": rootFrameTypes,
        @"rootBounds": MFScenePresenterOwnerRectGetter(
            rootView, @"bounds", &rootBoundsTypes),
        @"rootBoundsTypes": rootBoundsTypes,
        @"rootTransform": MFScenePresenterOwnerAffineTransformGetter(
            rootView, @"transform", &rootTransformTypes),
        @"rootTransformTypes": rootTransformTypes,
        @"rootWindowToken": MFScenePresenterOwnerObjectToken(rootWindow),
        @"rootLayerToken": MFScenePresenterOwnerObjectToken(rootLayer),
        @"rootLayerClass": MFScenePresenterOwnerClassToken(rootLayer),
        @"rootLayerFrame": MFScenePresenterOwnerRectGetter(
            rootLayer, @"frame", NULL),
        @"rootLayerBounds": MFScenePresenterOwnerRectGetter(
            rootLayer, @"bounds", NULL),
        @"rootLayerAffineTransform":
            MFScenePresenterOwnerAffineTransformGetter(
                rootLayer, @"affineTransform", &rootLayerTransformTypes),
        @"rootLayerAffineTransformTypes": rootLayerTransformTypes,
        @"viewCount": @(viewCount),
        @"viewTraversalTruncated": @(pendingViews.count > 0),
        @"layerCount": @(layerCount),
        @"layerTraversalTruncated": @(pendingLayers.count > 0),
        @"candidateViewClasses": [candidateViewClasses copy],
        @"candidateLayerClasses": [candidateLayerClasses copy],
        @"candidateLayerCount": @(candidateLayerClasses.count),
        @"contentsLayerCount": @(contentsLayerCount),
        @"concreteRemoteLayerEvidence": @(
            candidateLayerClasses.count > 0 || contentsLayerCount > 0),
        @"applicationSceneViewToken":
            MFScenePresenterOwnerObjectToken(applicationSceneView),
        @"applicationSceneViewClass":
            MFScenePresenterOwnerClassToken(applicationSceneView),
        @"applicationSceneViewFrame":
            MFScenePresenterOwnerRectGetter(
                applicationSceneView, @"frame", &applicationFrameTypes),
        @"applicationSceneViewFrameTypes": applicationFrameTypes,
        @"applicationSceneViewBounds":
            MFScenePresenterOwnerRectGetter(
                applicationSceneView, @"bounds", &applicationBoundsTypes),
        @"applicationSceneViewBoundsTypes": applicationBoundsTypes,
        @"applicationSceneViewTransform":
            MFScenePresenterOwnerAffineTransformGetter(
                applicationSceneView, @"transform",
                &applicationTransformTypes),
        @"applicationSceneViewTransformTypes": applicationTransformTypes,
        @"applicationSceneViewWindowToken":
            MFScenePresenterOwnerObjectToken(applicationWindow),
        @"sceneHandleToken": MFScenePresenterOwnerObjectToken(exactHandle),
        @"sceneHandleClass": MFScenePresenterOwnerClassToken(exactHandle),
        @"sceneHandleGetterTypes": handleTypes,
        @"applicationSceneHandleGetterTypes": applicationHandleTypes,
        @"sceneIdentifier":
            [sceneIdentifierValue isKindOfClass:NSString.class] ?
                sceneIdentifierValue : @"",
        @"sceneIdentifierGetterTypes": sceneIdentifierTypes,
        @"firstCandidateLayerToken":
            MFScenePresenterOwnerObjectToken(firstCandidateLayer),
        @"firstCandidateLayerClass":
            MFScenePresenterOwnerClassToken(firstCandidateLayer),
        @"firstCandidateLayerFrame": MFScenePresenterOwnerRectGetter(
            firstCandidateLayer, @"frame", NULL),
        @"firstCandidateLayerBounds": MFScenePresenterOwnerRectGetter(
            firstCandidateLayer, @"bounds", NULL),
        @"firstCandidateLayerAffineTransform":
            MFScenePresenterOwnerAffineTransformGetter(
                firstCandidateLayer, @"affineTransform",
                &candidateLayerTransformTypes),
        @"firstCandidateLayerAffineTransformTypes":
            candidateLayerTransformTypes
    };
}

static NSDictionary<NSString *, id> *
MFScenePresenterOwnerPresenterEvidenceV148(id presenter) {
    if (presenter == nil) {
        return @{
            @"alive": @NO,
            @"presenterToken": @"",
            @"presenterClass": @"",
            @"identifier": @"",
            @"presentationViewAvailable": @NO,
            @"relevantApplicationPresenter": @NO,
            @"viewEvidence":
                MFScenePresenterOwnerViewEvidenceV148(nil)
        };
    }
    NSString *identifierTypes = @"";
    id identifierValue = MFScenePresenterOwnerObjectGetter(
        presenter, @"identifier", &identifierTypes
    );
    NSString *identifier = [identifierValue isKindOfClass:NSString.class] ?
        identifierValue : @"";
    NSString *sceneTypes = @"";
    id scene = MFScenePresenterOwnerObjectGetter(
        presenter, @"scene", &sceneTypes
    );
    BOOL relevant = [identifier containsString:
        @"SBDeviceApplicationSceneViewController"] ||
        [identifier hasPrefix:@"sceneID:"];
    NSString *presentationViewTypes = @"";
    id presentationView = relevant ? MFScenePresenterOwnerObjectGetter(
        presenter, @"presentationView", &presentationViewTypes
    ) : nil;
    NSDictionary<NSString *, id> *viewEvidence =
        MFScenePresenterOwnerViewEvidenceV148(presentationView);
    Class presenterClass = [presenter class];
    return @{
        @"alive": @YES,
        @"presenterToken": MFScenePresenterOwnerObjectToken(presenter),
        @"presenterClass": MFScenePresenterOwnerClassToken(presenter),
        @"identifier": identifier,
        @"identifierGetterTypes": identifierTypes,
        @"sceneToken": MFScenePresenterOwnerObjectToken(scene),
        @"sceneClass": MFScenePresenterOwnerClassToken(scene),
        @"sceneGetterTypes": sceneTypes,
        @"presentationViewAvailable": @(presentationView != nil),
        @"presentationViewGetterTypes": presentationViewTypes,
        @"viewTraversalSkippedByIdentifier": @(!relevant),
        @"modifyPresentationContextTypes":
            MFScenePresenterOwnerMethodTypes(class_getInstanceMethod(
                presenterClass,
                NSSelectorFromString(@"modifyPresentationContext:"))),
        @"activateTypes": MFScenePresenterOwnerMethodTypes(
            class_getInstanceMethod(
                presenterClass, NSSelectorFromString(@"activate"))),
        @"deactivateTypes": MFScenePresenterOwnerMethodTypes(
            class_getInstanceMethod(
                presenterClass, NSSelectorFromString(@"deactivate"))),
        @"invalidateTypes": MFScenePresenterOwnerMethodTypes(
            class_getInstanceMethod(
                presenterClass, NSSelectorFromString(@"invalidate"))),
        @"relevantApplicationPresenter": @(relevant),
        @"viewEvidence": viewEvidence
    };
}

@interface MFScenePresenterOwnerObserver ()

@property (nonatomic, copy, nullable)
    MFScenePresenterOwnerObservationBlock storedObserverBlock;
@property (nonatomic, assign) BOOL hookInstalled;
@property (nonatomic, assign) NSUInteger installAttemptCount;
@property (nonatomic, copy) NSString *observedMethodTypes;
@property (nonatomic, copy)
    NSDictionary<NSString *, NSNumber *> *contractDetails;
@property (nonatomic, strong)
    NSMutableArray<MFScenePresenterOwnerHookTarget *> *hookTargets;
@property (nonatomic, strong)
    NSMapTable<id, MFScenePresenterOwnerShadowState *> *shadowStates;
@property (nonatomic, copy)
    NSArray<NSDictionary<NSString *, id> *> *hookTargetDiagnostics;
@property (nonatomic, assign) NSUInteger runtimeClassCount;
@property (nonatomic, assign) NSUInteger runtimeClassCopiedCount;
@property (nonatomic, assign) NSUInteger runtimeClassListGrowthCount;
@property (nonatomic, assign) NSUInteger directSetterImplementationCount;
@property (nonatomic, assign) NSUInteger exactSetterContractCount;
@property (nonatomic, assign) NSUInteger exactHookCandidateCount;
@property (nonatomic, assign) NSUInteger hookedTargetCount;
@property (nonatomic, assign) NSUInteger diagnosticOnlyHookedTargetCount;
@property (nonatomic, assign) NSUInteger authoritativeSetterShadowTargetCount;
@property (nonatomic, assign) NSUInteger postInstallVerifiedTargetCount;
@property (nonatomic, assign) NSUInteger rejectedTargetCount;
@property (nonatomic, assign) NSUInteger targetDiagnosticsDroppedCount;
@property (nonatomic, assign) NSUInteger nestedSetterInvocationCount;
@property (nonatomic, assign) NSUInteger unsafeNestedSetterInvocationCount;
@property (nonatomic, assign) NSUInteger shadowCapabilityIssuedCount;
@property (nonatomic, assign) NSUInteger shadowCapabilityConsumedCount;
@property (nonatomic, assign) NSUInteger shadowCapabilityRejectedCount;
@property (nonatomic, assign) NSUInteger handoffEvidenceCount;
@property (nonatomic, assign) NSUInteger handoffFollowupCount;
@property (nonatomic, copy) NSDictionary<NSString *, id> *lastObservation;
@property (nonatomic, copy) NSDictionary<NSString *, id>
    *lastHandoffEvidence;
@property (nonatomic, strong)
    NSMutableArray<NSDictionary<NSString *, id> *> *observationHistory;
@property (nonatomic, assign) NSUInteger observationCount;
@property (nonatomic, copy) NSString *lastObserverExceptionName;

- (void)publishOwner:(id)owner
        newPresenter:(id)newPresenter
             shadow:(NSDictionary<NSString *, id> *)shadow
 prePreviousPresenterEvidence:
            (NSDictionary<NSString *, id> *)prePreviousPresenterEvidence
 previousPresenterWeakBox:
            (MFScenePresenterOwnerWeakBox *)previousPresenterWeakBox
 setterRanOnMainThread:(BOOL)setterRanOnMainThread
    hookTargetClassName:(NSString *)hookTargetClassName
   hookTargetRelationship:(NSString *)hookTargetRelationship
            selector:(SEL)selector;
- (NSDictionary<NSString *, id> *)advanceShadowForOwner:(id)owner
                                           newPresenter:(id)newPresenter
                                setterRanOnMainThread:
                                    (BOOL)setterRanOnMainThread
                                      continuitySafe:(BOOL)continuitySafe
                                      hookTargetClass:(Class)hookTargetClass
                                 hookTargetRelationship:
                                    (NSString *)hookTargetRelationship
                                  hookImplementation:(IMP)hookImplementation
                                             selector:(SEL)selector;
- (void)invalidateShadowForOwner:(id)owner;
- (void)recordMainThreadObservation:
    (NSDictionary<NSString *, id> *)observation;
- (void)recordNestedSetterInvocation;
- (void)recordUnsafeNestedSetterInvocation;
- (MFScenePresenterOwnerWeakBox *)weakShadowPresenterBoxForOwner:(id)owner;
- (void)scheduleHandoffFollowupsForWeakBox:
            (MFScenePresenterOwnerWeakBox *)weakBox
                                      ownerToken:(NSString *)ownerToken
                                        sequence:(NSUInteger)sequence
                                       identifier:(NSString *)identifier;

@end

static void MFScenePresenterOwnerInvokeHook(
        id owner,
        SEL selector,
        id newPresenter,
        MFScenePresenterOwnerSetterImplementation originalSetter,
        Class hookTargetClass,
        IMP hookImplementation,
        NSString *hookTargetClassName,
        NSString *hookTargetRelationship) {
    BOOL setterRanOnMainThread = NSThread.isMainThread;
    MFScenePresenterOwnerObserver *observer =
        MFScenePresenterOwnerObserverInstance;
    if (originalSetter == NULL) {
        return;
    }

    BOOL outermostInvocation = MFScenePresenterOwnerHookDepth == 0;
    Class outermostTargetClass =
        (__bridge Class)MFScenePresenterOwnerOutermostTargetClass;
    BOOL nestedSuperclassInvocation = !outermostInvocation &&
        MFScenePresenterOwnerOutermostOwnerToken ==
            (__bridge void *)owner &&
        MFScenePresenterOwnerOutermostPresenterToken ==
            (__bridge void *)newPresenter &&
        outermostTargetClass != Nil && hookTargetClass != Nil &&
        outermostTargetClass != hookTargetClass &&
        MFScenePresenterOwnerClassIsSubclassOfClass(
            outermostTargetClass, hookTargetClass);
    BOOL unsafeNestedInvocation = !outermostInvocation &&
        !nestedSuperclassInvocation;
    if (outermostInvocation) {
        MFScenePresenterOwnerOutermostOwnerToken = (__bridge void *)owner;
        MFScenePresenterOwnerOutermostPresenterToken =
            (__bridge void *)newPresenter;
        MFScenePresenterOwnerOutermostTargetClass =
            (__bridge void *)hookTargetClass;
        MFScenePresenterOwnerOutermostContinuityUnsafe = NO;
    } else if (unsafeNestedInvocation) {
        MFScenePresenterOwnerOutermostContinuityUnsafe = YES;
    }
    MFScenePresenterOwnerHookDepth += 1;
    @try {
        if (nestedSuperclassInvocation) {
            [observer recordNestedSetterInvocation];
            originalSetter(owner, selector, newPresenter);
            return;
        }
        if (unsafeNestedInvocation) {
            [observer recordUnsafeNestedSetterInvocation];
            [observer invalidateShadowForOwner:owner];
            originalSetter(owner, selector, newPresenter);
            return;
        }
        if (observer == nil) {
            originalSetter(owner, selector, newPresenter);
            return;
        }

        MFScenePresenterOwnerWeakBox *previousPresenterWeakBox =
            [observer weakShadowPresenterBoxForOwner:owner];
        NSDictionary<NSString *, id> *prePreviousPresenterEvidence =
            MFScenePresenterOwnerPresenterEvidenceV148(
                previousPresenterWeakBox.object
            );
        originalSetter(owner, selector, newPresenter);

        @try {
            NSDictionary<NSString *, id> *shadow =
                [observer advanceShadowForOwner:owner
                                    newPresenter:newPresenter
                         setterRanOnMainThread:setterRanOnMainThread
                               continuitySafe:
                    !MFScenePresenterOwnerOutermostContinuityUnsafe
                               hookTargetClass:hookTargetClass
                          hookTargetRelationship:
                    hookTargetRelationship ?: @""
                           hookImplementation:hookImplementation
                                      selector:selector];
            [observer publishOwner:owner
                      newPresenter:newPresenter
                            shadow:shadow
      prePreviousPresenterEvidence:prePreviousPresenterEvidence
        previousPresenterWeakBox:previousPresenterWeakBox
               setterRanOnMainThread:setterRanOnMainThread
                  hookTargetClassName:hookTargetClassName ?: @""
               hookTargetRelationship:
                    hookTargetRelationship ?: @""
                          selector:selector];
        } @catch (__unused NSException *exception) {
            // Observation happens after the native setter and must never alter
            // its return or propagate an observer-side failure.
        }
    } @finally {
        MFScenePresenterOwnerHookDepth -= 1;
        if (MFScenePresenterOwnerHookDepth == 0) {
            MFScenePresenterOwnerOutermostOwnerToken = NULL;
            MFScenePresenterOwnerOutermostPresenterToken = NULL;
            MFScenePresenterOwnerOutermostTargetClass = NULL;
            MFScenePresenterOwnerOutermostContinuityUnsafe = NO;
        }
    }
}

@implementation MFScenePresenterOwnerObserver

+ (instancetype)sharedObserver {
    static MFScenePresenterOwnerObserver *observer = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        observer = [self new];
        observer.observedMethodTypes = @"";
        observer.contractDetails = @{};
        observer.hookTargets = [NSMutableArray array];
        observer.shadowStates = [NSMapTable
            mapTableWithKeyOptions:
                NSPointerFunctionsWeakMemory |
                NSPointerFunctionsObjectPointerPersonality
                     valueOptions:NSPointerFunctionsStrongMemory];
        observer.hookTargetDiagnostics = @[];
        observer.lastObservation = @{};
        observer.lastHandoffEvidence = @{};
        observer.observationHistory = [NSMutableArray array];
        observer.lastObserverExceptionName = @"";
        MFScenePresenterOwnerObserverInstance = observer;
    });
    return observer;
}

- (MFScenePresenterOwnerObservationBlock)observerBlock {
    @synchronized (self) {
        return [self.storedObserverBlock copy];
    }
}

- (void)setObserverBlock:(MFScenePresenterOwnerObservationBlock)observerBlock {
    @synchronized (self) {
        self.storedObserverBlock = [observerBlock copy];
    }
}

- (void)installHook {
    @synchronized (self) {
        if (self.hookInstalled) {
            return;
        }
        self.installAttemptCount += 1;
        MFScenePresenterOwnerObserverInstance = self;
        Class ownerClass = NSClassFromString(
            MFScenePresenterOwnerClassName);
        SEL setterSelector = NSSelectorFromString(
            MFScenePresenterOwnerSetterName);
        SEL getterSelector = NSSelectorFromString(
            MFScenePresenterOwnerActiveGetterName);
        Method method = ownerClass == Nil ? NULL :
            class_getInstanceMethod(ownerClass, setterSelector);
        self.observedMethodTypes =
            MFScenePresenterOwnerMethodTypes(method);
        self.contractDetails =
            MFScenePresenterOwnerSetterContractDetails(method);

        int runtimeClassCount = objc_getClassList(NULL, 0);
        if (runtimeClassCount <= 0) {
            return;
        }
        self.runtimeClassCount = (NSUInteger)runtimeClassCount;
        Class __unsafe_unretained *runtimeClasses =
            (Class __unsafe_unretained *)calloc(
                (size_t)runtimeClassCount, sizeof(Class));
        if (runtimeClasses == NULL) {
            return;
        }
        int copiedClassCount = objc_getClassList(
            runtimeClasses, runtimeClassCount);
        int safeCopiedClassCount = copiedClassCount;
        if (safeCopiedClassCount < 0) {
            safeCopiedClassCount = 0;
        }
        if (safeCopiedClassCount > runtimeClassCount) {
            self.runtimeClassListGrowthCount =
                (NSUInteger)(safeCopiedClassCount - runtimeClassCount);
            safeCopiedClassCount = runtimeClassCount;
        }
        self.runtimeClassCopiedCount =
            (NSUInteger)safeCopiedClassCount;
        NSMutableArray<NSString *> *runtimeClassNames =
            [NSMutableArray arrayWithCapacity:
                safeCopiedClassCount > 0 ?
                    (NSUInteger)safeCopiedClassCount : 0];
        for (int index = 0; index < safeCopiedClassCount; index += 1) {
            Class candidate = runtimeClasses[index];
            NSString *className = candidate == Nil ? @"" :
                NSStringFromClass(candidate);
            if (className.length > 0) {
                [runtimeClassNames addObject:className];
            }
        }
        free(runtimeClasses);
        [runtimeClassNames sortUsingSelector:
            @selector(localizedStandardCompare:)];

        NSMutableArray<NSDictionary<NSString *, id> *> *diagnostics =
            [NSMutableArray array];
        for (NSString *className in runtimeClassNames) {
            Class candidate = objc_getClass(className.UTF8String);
            Method directSetter =
                MFScenePresenterOwnerDirectInstanceMethod(
                    candidate, setterSelector);
            if (directSetter == NULL) {
                continue;
            }
            self.directSetterImplementationCount += 1;

            Method effectiveGetter = class_getInstanceMethod(
                candidate, getterSelector);
            Method directGetter =
                MFScenePresenterOwnerDirectInstanceMethod(
                    candidate, getterSelector);
            BOOL setterContractValid =
                MFScenePresenterOwnerSetterContract(directSetter);
            BOOL getterContractValid =
                MFScenePresenterOwnerActiveGetterContract(effectiveGetter);
            if (setterContractValid) {
                self.exactSetterContractCount += 1;
            }
            NSString *relationship =
                MFScenePresenterOwnerClassRelationship(
                    candidate, ownerClass);
            NSMutableDictionary<NSString *, id> *entry =
                [@{
                    @"className": className,
                    @"superclassName": class_getSuperclass(candidate) == Nil ?
                        @"" : NSStringFromClass(
                            class_getSuperclass(candidate)),
                    @"ownerRelationship": relationship,
                    @"setterImplementation": @"direct",
                    @"setterTypes":
                        MFScenePresenterOwnerMethodTypes(directSetter),
                    @"setterContractValid": @(setterContractValid),
                    @"activeGetterImplementation":
                        MFScenePresenterOwnerImplementationSource(
                            directGetter, effectiveGetter),
                    @"activeGetterTypes":
                        MFScenePresenterOwnerMethodTypes(effectiveGetter),
                    @"activeGetterContractValid": @(getterContractValid)
                } mutableCopy];

            if (!setterContractValid) {
                self.rejectedTargetCount += 1;
                entry[@"disposition"] = @"rejected-setter-abi";
            } else {
                self.exactHookCandidateCount += 1;
                IMP directOriginal = method_getImplementation(directSetter);
                if (directOriginal == NULL) {
                    self.rejectedTargetCount += 1;
                    entry[@"disposition"] = @"rejected-missing-original";
                } else {
                    MFScenePresenterOwnerHookTarget *target =
                        [MFScenePresenterOwnerHookTarget new];
                    target.targetClass = candidate;
                    target.className = className;
                    target.relationship = relationship;
                    target.originalSetter =
                        (MFScenePresenterOwnerSetterImplementation)
                            directOriginal;
                    MFScenePresenterOwnerHookTarget *hookTarget = target;
                    IMP hookImplementation = imp_implementationWithBlock(
                        ^(id owner, id newPresenter) {
                            MFScenePresenterOwnerSetterImplementation
                                originalSetter = hookTarget.originalSetter;
                            MFScenePresenterOwnerInvokeHook(
                                owner,
                                setterSelector,
                                newPresenter,
                                originalSetter,
                                hookTarget.targetClass,
                                hookTarget.hookImplementation,
                                hookTarget.className,
                                hookTarget.relationship
                            );
                        }
                    );
                    target.hookImplementation = hookImplementation;
                    IMP returnedOriginal = NULL;
                    if (hookImplementation != NULL) {
                        MSHookMessageEx(
                            candidate,
                            setterSelector,
                            hookImplementation,
                            &returnedOriginal
                        );
                    }
                    if (returnedOriginal != NULL) {
                        target.originalSetter =
                            (MFScenePresenterOwnerSetterImplementation)
                                returnedOriginal;
                        [self.hookTargets addObject:target];
                        self.hookedTargetCount += 1;
                        BOOL postInstallVerified =
                            method_getImplementation(directSetter) ==
                                hookImplementation;
                        if (postInstallVerified) {
                            self.postInstallVerifiedTargetCount += 1;
                        }
                        BOOL setterShadowAuthorityEligible =
                            postInstallVerified &&
                            [relationship isEqualToString:@"owner-base"];
                        if (setterShadowAuthorityEligible) {
                            self.authoritativeSetterShadowTargetCount += 1;
                        } else {
                            self.diagnosticOnlyHookedTargetCount += 1;
                        }
                        entry[@"disposition"] = setterShadowAuthorityEligible ?
                            @"hooked-setter-shadow" :
                            @"hooked-setter-shadow-diagnostic";
                        entry[@"getterUsedForHookAdmission"] = @NO;
                        entry[@"authoritativeForTakeover"] =
                            @(setterShadowAuthorityEligible);
                        entry[@"evidenceMode"] =
                            @"main-thread-setter-shadow-after-seed";
                        entry[@"postInstallImplementationMatchesHook"] =
                            @(postInstallVerified);
                    } else {
                        self.rejectedTargetCount += 1;
                        entry[@"disposition"] = @"hook-install-failed";
                        entry[@"postInstallImplementationMatchesHook"] = @NO;
                    }
                }
            }

            if (diagnostics.count <
                    MFScenePresenterOwnerTargetDiagnosticsLimit) {
                [diagnostics addObject:[entry copy]];
            } else {
                self.targetDiagnosticsDroppedCount += 1;
            }
        }
        self.hookTargetDiagnostics = [diagnostics copy];
        self.hookInstalled = self.hookedTargetCount > 0;
    }
}

- (MFScenePresenterOwnerWeakBox *)weakShadowPresenterBoxForOwner:(id)owner {
    MFScenePresenterOwnerWeakBox *box =
        [MFScenePresenterOwnerWeakBox new];
    if (owner == nil) {
        return box;
    }
    @synchronized (self) {
        MFScenePresenterOwnerShadowState *state =
            [self.shadowStates objectForKey:owner];
        box.object = state.lastPresenter;
    }
    return box;
}

- (void)publishOwner:(id)owner
        newPresenter:(id)newPresenter
             shadow:(NSDictionary<NSString *, id> *)shadow
 prePreviousPresenterEvidence:
            (NSDictionary<NSString *, id> *)prePreviousPresenterEvidence
 previousPresenterWeakBox:
            (MFScenePresenterOwnerWeakBox *)previousPresenterWeakBox
 setterRanOnMainThread:(BOOL)setterRanOnMainThread
    hookTargetClassName:(NSString *)hookTargetClassName
   hookTargetRelationship:(NSString *)hookTargetRelationship
            selector:(SEL)selector {
    // The hook reaches this method only after the original setter returned;
    // take the timestamp before any optional diagnostic getter is evaluated.
    NSDate *capturedAt = [NSDate date];
    NSString *identifierGetterTypes = @"";
    id identifierValue = MFScenePresenterOwnerObjectGetter(
        newPresenter, @"identifier", &identifierGetterTypes);
    NSString *newPresenterIdentifier =
        [identifierValue isKindOfClass:NSString.class] ?
            identifierValue : @"";
    NSDictionary<NSString *, id> *prePreviousEvidence =
        [prePreviousPresenterEvidence isKindOfClass:NSDictionary.class] ?
            prePreviousPresenterEvidence :
            MFScenePresenterOwnerPresenterEvidenceV148(nil);
    NSDictionary<NSString *, id> *postPreviousEvidence =
        MFScenePresenterOwnerPresenterEvidenceV148(
            previousPresenterWeakBox.object
        );
    NSDictionary<NSString *, id> *newPresenterEvidence =
        MFScenePresenterOwnerPresenterEvidenceV148(newPresenter);
    BOOL handoffRelevant =
        [prePreviousEvidence[@"relevantApplicationPresenter"] boolValue] ||
        [postPreviousEvidence[@"relevantApplicationPresenter"] boolValue] ||
        [newPresenterEvidence[@"relevantApplicationPresenter"] boolValue];
    NSString *handoffTransition = newPresenter == nil ?
        @"release-to-nil" :
        ([prePreviousEvidence[@"alive"] boolValue] ?
            @"replace-presenter" : @"assign-presenter");

    id shadowPreviousPresenter = shadow[@"previousPresenterObject"];
    shadowPreviousPresenter = shadowPreviousPresenter == NSNull.null ? nil :
        shadowPreviousPresenter;
    id scene = shadow[@"newPresenterSceneObject"];
    scene = scene == NSNull.null ? nil : scene;
    id ownerScene = shadow[@"ownerSceneObject"];
    ownerScene = ownerScene == NSNull.null ? nil : ownerScene;
    id previousScene = shadow[@"previousPresenterSceneObject"];
    previousScene = previousScene == NSNull.null ? nil : previousScene;
    id capability = shadow[@"capabilityObject"];
    capability = capability == NSNull.null ? nil : capability;
    id epoch = shadow[@"epochObject"];
    epoch = epoch == NSNull.null ? nil : epoch;
    Class hookTargetClass = (Class)shadow[@"hookTargetClassObject"];
    if ((id)hookTargetClass == NSNull.null) {
        hookTargetClass = Nil;
    }
    NSString *sceneGetterTypes = shadow[@"newPresenterSceneGetterTypes"] ?: @"";
    NSString *ownerSceneGetterTypes = shadow[@"ownerSceneGetterTypes"] ?: @"";
    NSString *previousSceneGetterTypes =
        shadow[@"previousPresenterSceneGetterTypes"] ?: @"";
    Method runtimeActiveGetter = class_getInstanceMethod(
        owner == nil ? Nil : object_getClass(owner),
        NSSelectorFromString(MFScenePresenterOwnerActiveGetterName));
    NSString *runtimeActiveGetterTypes =
        MFScenePresenterOwnerMethodTypes(runtimeActiveGetter);
    BOOL runtimeActiveGetterContractValid =
        MFScenePresenterOwnerActiveGetterContract(runtimeActiveGetter);
    BOOL shadowAuthorityCandidate =
        [shadow[@"authorityCandidate"] boolValue];
    NSString *observationMode = shadowAuthorityCandidate ?
        @"setter-shadow-v1" :
        @"setter-shadow-diagnostic";
    NSString *methodTypes = @"";
    @synchronized (self) {
        methodTypes = [self.observedMethodTypes copy] ?: @"";
    }
    NSDictionary<NSString *, id> *observation = @{
        @"capturedAt": capturedAt,
        @"selector": NSStringFromSelector(selector) ?: @"",
        @"methodTypes": methodTypes,
        @"hookTargetClassName": hookTargetClassName ?: @"",
        @"hookTargetRelationship": hookTargetRelationship ?: @"",
        @"actualReceiverRuntimeClass":
            MFScenePresenterOwnerRuntimeClassToken(owner),
        @"observationMode": observationMode,
        @"authoritativeForTakeover": @(shadowAuthorityCandidate),
        @"mutationEligible": @(shadowAuthorityCandidate),
        @"ownerObject": owner ?: NSNull.null,
        @"ownerToken": MFScenePresenterOwnerObjectToken(owner),
        @"ownerClass": MFScenePresenterOwnerClassToken(owner),
        @"newPresenterToken":
            MFScenePresenterOwnerObjectToken(newPresenter),
        @"newPresenterClass":
            MFScenePresenterOwnerClassToken(newPresenter),
        @"newPresenterObject": newPresenter ?: NSNull.null,
        @"newPresenterIdentifier": newPresenterIdentifier,
        @"identifierGetterTypes": identifierGetterTypes ?: @"",
        @"handoffEvidenceVersion": @148,
        @"handoffRelevant": @(handoffRelevant),
        @"handoffTransition": handoffTransition,
        @"prePreviousPresenterEvidence": prePreviousEvidence,
        @"postPreviousPresenterEvidence": postPreviousEvidence,
        @"newPresenterEvidence": newPresenterEvidence,
        // The runtime getter is absent on the verified device.  Never relabel
        // setter-shadow objects as getter-derived old/current evidence.
        @"oldPresenterObject": NSNull.null,
        @"oldPresenterToken": @"",
        @"oldPresenterClass": @"",
        @"currentPresenterObject": NSNull.null,
        @"currentPresenterToken": @"",
        @"currentPresenterClass": @"",
        @"shadowPreviousPresenterObject":
            shadowPreviousPresenter ?: NSNull.null,
        @"shadowPreviousPresenterToken":
            MFScenePresenterOwnerObjectToken(shadowPreviousPresenter),
        @"shadowPreviousPresenterClass":
            MFScenePresenterOwnerClassToken(shadowPreviousPresenter),
        @"shadowNewPresenterObject": newPresenter ?: NSNull.null,
        @"shadowNewPresenterToken":
            MFScenePresenterOwnerObjectToken(newPresenter),
        @"shadowNewPresenterClass":
            MFScenePresenterOwnerClassToken(newPresenter),
        @"shadowPreviousPresenterSceneObject":
            previousScene ?: NSNull.null,
        @"shadowPreviousPresenterSceneToken":
            MFScenePresenterOwnerObjectToken(previousScene),
        @"shadowPreviousPresenterSceneGetterTypes":
            previousSceneGetterTypes,
        @"shadowKnownBefore": shadow[@"knownBefore"] ?: @NO,
        @"shadowContinuityValidBefore":
            shadow[@"continuityValidBefore"] ?: @NO,
        @"shadowSequence": shadow[@"sequence"] ?: @0,
        @"shadowSceneObjectsExact":
            shadow[@"sceneObjectsExact"] ?: @NO,
        @"shadowTargetIntegrityValid":
            shadow[@"targetIntegrityValid"] ?: @NO,
        @"shadowInvocationContinuitySafe":
            shadow[@"invocationContinuitySafe"] ?: @NO,
        @"shadowAuthorityCandidate": @(shadowAuthorityCandidate),
        @"shadowEvidenceAuthoritative": @(shadowAuthorityCandidate),
        @"shadowOwnerEpochObject": epoch ?: NSNull.null,
        @"shadowOwnerEpochToken": MFScenePresenterOwnerObjectToken(epoch),
        @"shadowCapabilityObject": capability ?: NSNull.null,
        @"shadowCapabilityToken":
            MFScenePresenterOwnerObjectToken(capability),
        @"shadowCapabilitySequence": shadowAuthorityCandidate ?
            (shadow[@"sequence"] ?: @0) : @0,
        @"shadowHookTargetClassObject":
            hookTargetClass == Nil ? NSNull.null : (id)hookTargetClass,
        @"shadowHookTargetClassName":
            hookTargetClass == Nil ? @"" : NSStringFromClass(hookTargetClass),
        @"shadowHookImplementationToken":
            shadow[@"hookImplementationToken"] ?: @"",
        @"prioritizedGetterName":
            MFScenePresenterOwnerActiveGetterName,
        @"prioritizedGetterTypes": runtimeActiveGetterTypes ?: @"",
        @"runtimeActiveGetterContractValid":
            @(runtimeActiveGetterContractValid),
        @"prioritizedGetterAvailable": @NO,
        @"oldPresenterGetterSucceeded": @NO,
        @"currentPresenterGetterSucceeded": @NO,
        @"postCurrentMatchesArgument": @NO,
        @"setterRanOnMainThread": @(setterRanOnMainThread),
        @"sceneObject": scene ?: NSNull.null,
        @"sceneToken": MFScenePresenterOwnerObjectToken(scene),
        @"sceneClass": MFScenePresenterOwnerClassToken(scene),
        @"sceneGetterTypes": sceneGetterTypes ?: @"",
        @"ownerSceneObject": ownerScene ?: NSNull.null,
        @"ownerSceneToken": MFScenePresenterOwnerObjectToken(ownerScene),
        @"ownerSceneClass": MFScenePresenterOwnerClassToken(ownerScene),
        @"ownerSceneGetterTypes": ownerSceneGetterTypes ?: @"",
        @"synchronousDelivery": @(setterRanOnMainThread),
        @"originalReturned": @YES,
        @"observerOnly": @YES,
        @"argumentsMutated": @NO,
        @"ownerStateMutated": @NO,
        @"workspaceClassificationPerformed": @NO
    };

    __weak typeof(self) weakSelf = self;
    void (^deliver)(void) = ^{
        MFScenePresenterOwnerObserver *strongSelf = weakSelf;
        if (strongSelf == nil) {
            return;
        }
        [strongSelf recordMainThreadObservation:observation];
    };
    if (NSThread.isMainThread) {
        deliver();
    } else {
        dispatch_async(dispatch_get_main_queue(), deliver);
    }
    if (handoffRelevant && newPresenter == nil) {
        [self scheduleHandoffFollowupsForWeakBox:previousPresenterWeakBox
                                      ownerToken:
            MFScenePresenterOwnerObjectToken(owner)
                                        sequence:
            [shadow[@"sequence"] unsignedIntegerValue]
                                       identifier:
            prePreviousEvidence[@"identifier"] ?: @""];
    }
}

- (void)scheduleHandoffFollowupsForWeakBox:
            (MFScenePresenterOwnerWeakBox *)weakBox
                                      ownerToken:(NSString *)ownerToken
                                        sequence:(NSUInteger)sequence
                                       identifier:(NSString *)identifier {
    if (weakBox == nil) {
        return;
    }
    for (NSNumber *delayValue in @[@0.0, @0.05, @0.25, @1.0]) {
        NSTimeInterval delay = delayValue.doubleValue;
        void (^sample)(void) = ^{
            NSDictionary<NSString *, id> *evidence =
                MFScenePresenterOwnerPresenterEvidenceV148(
                    weakBox.object
                );
            NSDictionary<NSString *, id> *viewEvidence =
                [evidence[@"viewEvidence"]
                    isKindOfClass:NSDictionary.class] ?
                    evidence[@"viewEvidence"] : @{};
            NSLog(@"[MeiFlow] small-window evidence stage=presenter-handoff-followup-v148 owner=%@ sequence=%lu delay=%.2f presenterAlive=%d presenter=%@ identifier=%@ presentationViewAvailable=%d presentationView=%@ viewBounds=%@ applicationSceneView=%@ applicationBounds=%@ applicationWindow=%@ sceneHandle=%@ sceneIdentifier=%@ candidateLayers=%@ contentsLayers=%@ concreteRemoteLayer=%d observerOnly=1 ownerStateMutated=0",
                  ownerToken ?: @"",
                  (unsigned long)sequence,
                  delay,
                  [evidence[@"alive"] boolValue],
                  evidence[@"presenterToken"] ?: @"",
                  evidence[@"identifier"] ?: identifier ?: @"",
                  [evidence[@"presentationViewAvailable"] boolValue],
                  viewEvidence[@"rootViewToken"] ?: @"",
                  viewEvidence[@"rootBounds"] ?: @"",
                  viewEvidence[@"applicationSceneViewToken"] ?: @"",
                  viewEvidence[@"applicationSceneViewBounds"] ?: @"",
                  viewEvidence[@"applicationSceneViewWindowToken"] ?: @"",
                  viewEvidence[@"sceneHandleToken"] ?: @"",
                  viewEvidence[@"sceneIdentifier"] ?: @"",
                  viewEvidence[@"candidateLayerClasses"] ?: @[],
                  viewEvidence[@"contentsLayerCount"] ?: @0,
                  [viewEvidence[@"concreteRemoteLayerEvidence"]
                      boolValue]);
            @synchronized (self) {
                self.handoffFollowupCount += 1;
            }
        };
        if (delay <= 0.0) {
            dispatch_async(dispatch_get_main_queue(), sample);
        } else {
            dispatch_after(dispatch_time(
                DISPATCH_TIME_NOW,
                (int64_t)(delay * NSEC_PER_SEC)
            ), dispatch_get_main_queue(), sample);
        }
    }
}

- (NSDictionary<NSString *, id> *)advanceShadowForOwner:(id)owner
                                           newPresenter:(id)newPresenter
                                setterRanOnMainThread:
                                    (BOOL)setterRanOnMainThread
                                      continuitySafe:(BOOL)continuitySafe
                                      hookTargetClass:(Class)hookTargetClass
                                 hookTargetRelationship:
                                    (NSString *)hookTargetRelationship
                                  hookImplementation:(IMP)hookImplementation
                                             selector:(SEL)selector {
    if (owner == nil) {
        return @{
            @"previousPresenterObject": NSNull.null,
            @"knownBefore": @NO,
            @"continuityValidBefore": @NO,
            @"sequence": @0,
            @"authorityCandidate": @NO,
            @"capabilityObject": NSNull.null,
            @"epochObject": NSNull.null,
            @"newPresenterSceneObject": NSNull.null,
            @"ownerSceneObject": NSNull.null,
            @"previousPresenterSceneObject": NSNull.null,
            @"newPresenterSceneGetterTypes": @"",
            @"ownerSceneGetterTypes": @"",
            @"previousPresenterSceneGetterTypes": @"",
            @"sceneObjectsExact": @NO,
            @"targetIntegrityValid": @NO,
            @"invocationContinuitySafe": @NO,
            @"hookTargetClassObject": NSNull.null,
            @"hookImplementationToken": @""
        };
    }

    MFScenePresenterOwnerShadowState *state = nil;
    id previousPresenter = nil;
    BOOL knownBefore = NO;
    BOOL continuityValidBefore = NO;
    NSUInteger sequence = 0;
    @synchronized (self) {
        state = [self.shadowStates objectForKey:owner];
        if (state == nil) {
            state = [MFScenePresenterOwnerShadowState new];
            [self.shadowStates setObject:state forKey:owner];
        }
        previousPresenter = state.lastPresenter;
        knownBefore = state.known;
        continuityValidBefore = state.continuityValid;
        state.sequence += 1;
        sequence = state.sequence;
        // Every setter invalidates an older unconsumed capability before any
        // potentially reentrant private getter is evaluated.
        state.capabilityObject = nil;
        state.capabilityPreviousPresenter = nil;
        state.capabilityNewPresenter = nil;
        state.capabilitySequence = 0;
        state.capabilityHookTargetClass = Nil;
        state.capabilityHookImplementation = NULL;
    }

    NSString *newSceneGetterTypes = @"";
    id newScene = MFScenePresenterOwnerObjectGetter(
        newPresenter, @"scene", &newSceneGetterTypes);
    NSString *ownerSceneGetterTypes = @"";
    id ownerScene = MFScenePresenterOwnerObjectGetter(
        owner, @"scene", &ownerSceneGetterTypes);
    NSString *previousSceneGetterTypes = @"";
    id previousScene = MFScenePresenterOwnerObjectGetter(
        previousPresenter, @"scene", &previousSceneGetterTypes);

    Method targetDirectMethod =
        MFScenePresenterOwnerDirectInstanceMethod(hookTargetClass, selector);
    IMP targetCurrentImplementation = targetDirectMethod == NULL ? NULL :
        method_getImplementation(targetDirectMethod);
    Class runtimeClass = object_getClass(owner);
    Method runtimeEffectiveMethod = runtimeClass == Nil ? NULL :
        class_getInstanceMethod(runtimeClass, selector);
    IMP runtimeEffectiveImplementation = runtimeEffectiveMethod == NULL ? NULL :
        method_getImplementation(runtimeEffectiveMethod);
    BOOL targetIntegrityValid =
        [hookTargetRelationship isEqualToString:@"owner-base"] &&
        hookTargetClass != Nil && hookImplementation != NULL &&
        targetCurrentImplementation == hookImplementation &&
        runtimeEffectiveImplementation == hookImplementation;
    BOOL currentScenesExact = newPresenter != nil && newScene != nil &&
        ownerScene != nil && newScene == ownerScene;
    BOOL sceneObjectsExact = currentScenesExact &&
        previousPresenter != nil && previousScene == newScene;
    // A diagnostic getter may itself reenter the hooked setter.  Re-read the
    // thread-local taint after every getter instead of trusting the BOOL value
    // captured before those calls.
    BOOL invocationContinuitySafe = continuitySafe &&
        !MFScenePresenterOwnerOutermostContinuityUnsafe;
    BOOL transitionInputValid = setterRanOnMainThread &&
        invocationContinuitySafe &&
        targetIntegrityValid && currentScenesExact;

    BOOL authorityCandidate = NO;
    id capability = nil;
    id epoch = nil;
    @synchronized (self) {
        MFScenePresenterOwnerShadowState *currentState =
            [self.shadowStates objectForKey:owner];
        BOOL stateSnapshotStillExact = currentState == state &&
            state.sequence == sequence && state.known == knownBefore &&
            state.lastPresenter == previousPresenter;
        if (!stateSnapshotStillExact || !transitionInputValid) {
            state.known = NO;
            state.continuityValid = NO;
            state.lastPresenter = nil;
            state.epochObject = nil;
        } else if (!knownBefore || !continuityValidBefore ||
                   previousPresenter == nil) {
            // A clean event after any discontinuity is a seed only.
            state.known = YES;
            state.continuityValid = YES;
            state.lastPresenter = newPresenter;
            state.epochObject = [NSObject new];
        } else {
            state.known = YES;
            state.continuityValid = YES;
            state.lastPresenter = newPresenter;
            if (previousPresenter != newPresenter && sceneObjectsExact) {
                capability = [NSObject new];
                state.capabilityObject = capability;
                state.capabilityPreviousPresenter = previousPresenter;
                state.capabilityNewPresenter = newPresenter;
                state.capabilitySequence = sequence;
                state.capabilityHookTargetClass = hookTargetClass;
                state.capabilityHookImplementation = hookImplementation;
                authorityCandidate = YES;
                self.shadowCapabilityIssuedCount += 1;
            }
        }
        epoch = state.epochObject;
    }

    return @{
        @"previousPresenterObject": previousPresenter ?: NSNull.null,
        @"knownBefore": @(knownBefore),
        @"continuityValidBefore": @(continuityValidBefore),
        @"sequence": @(sequence),
        @"authorityCandidate": @(authorityCandidate),
        @"capabilityObject": capability ?: NSNull.null,
        @"epochObject": epoch ?: NSNull.null,
        @"newPresenterSceneObject": newScene ?: NSNull.null,
        @"ownerSceneObject": ownerScene ?: NSNull.null,
        @"previousPresenterSceneObject": previousScene ?: NSNull.null,
        @"newPresenterSceneGetterTypes": newSceneGetterTypes ?: @"",
        @"ownerSceneGetterTypes": ownerSceneGetterTypes ?: @"",
        @"previousPresenterSceneGetterTypes":
            previousSceneGetterTypes ?: @"",
        @"sceneObjectsExact": @(sceneObjectsExact),
        @"targetIntegrityValid": @(targetIntegrityValid),
        @"invocationContinuitySafe": @(invocationContinuitySafe),
        @"hookTargetClassObject":
            hookTargetClass == Nil ? NSNull.null : (id)hookTargetClass,
        @"hookImplementationToken": hookImplementation == NULL ? @"" :
            [NSString stringWithFormat:@"%p", hookImplementation]
    };
}

- (void)invalidateShadowForOwner:(id)owner {
    if (owner == nil) {
        return;
    }
    @synchronized (self) {
        MFScenePresenterOwnerShadowState *state =
            [self.shadowStates objectForKey:owner];
        if (state == nil) {
            state = [MFScenePresenterOwnerShadowState new];
            [self.shadowStates setObject:state forKey:owner];
        }
        state.sequence += 1;
        state.known = NO;
        state.continuityValid = NO;
        state.lastPresenter = nil;
        state.epochObject = nil;
        state.capabilityObject = nil;
        state.capabilityPreviousPresenter = nil;
        state.capabilityNewPresenter = nil;
        state.capabilitySequence = 0;
        state.capabilityHookTargetClass = Nil;
        state.capabilityHookImplementation = NULL;
    }
}

- (BOOL)consumeAuthoritativeShadowObservation:
        (NSDictionary<NSString *, id> *)observation {
    if (!NSThread.isMainThread ||
        ![observation isKindOfClass:NSDictionary.class] ||
        ![observation[@"observationMode"] isEqualToString:
            @"setter-shadow-v1"] ||
        ![observation[@"shadowAuthorityCandidate"] boolValue] ||
        ![observation[@"authoritativeForTakeover"] boolValue] ||
        ![observation[@"mutationEligible"] boolValue] ||
        [observation[@"prioritizedGetterAvailable"] boolValue] ||
        [observation[@"oldPresenterGetterSucceeded"] boolValue] ||
        [observation[@"currentPresenterGetterSucceeded"] boolValue] ||
        [observation[@"postCurrentMatchesArgument"] boolValue] ||
        observation[@"oldPresenterObject"] != NSNull.null ||
        observation[@"currentPresenterObject"] != NSNull.null) {
        @synchronized (self) {
            self.shadowCapabilityRejectedCount += 1;
        }
        return NO;
    }

    id owner = observation[@"ownerObject"];
    id previousPresenter = observation[@"shadowPreviousPresenterObject"];
    id newPresenter = observation[@"shadowNewPresenterObject"];
    id capability = observation[@"shadowCapabilityObject"];
    id epoch = observation[@"shadowOwnerEpochObject"];
    Class hookTargetClass =
        (Class)observation[@"shadowHookTargetClassObject"];
    if (owner == nil || owner == NSNull.null ||
        previousPresenter == nil || previousPresenter == NSNull.null ||
        newPresenter == nil || newPresenter == NSNull.null ||
        capability == nil || capability == NSNull.null ||
        epoch == nil || epoch == NSNull.null ||
        hookTargetClass == Nil || (id)hookTargetClass == NSNull.null ||
        previousPresenter == newPresenter ||
        observation[@"newPresenterObject"] != newPresenter ||
        ![observation[@"ownerToken"] isEqualToString:
            MFScenePresenterOwnerObjectToken(owner)] ||
        ![observation[@"shadowPreviousPresenterToken"] isEqualToString:
            MFScenePresenterOwnerObjectToken(previousPresenter)] ||
        ![observation[@"shadowNewPresenterToken"] isEqualToString:
            MFScenePresenterOwnerObjectToken(newPresenter)] ||
        ![observation[@"shadowCapabilityToken"] isEqualToString:
            MFScenePresenterOwnerObjectToken(capability)] ||
        ![observation[@"shadowOwnerEpochToken"] isEqualToString:
            MFScenePresenterOwnerObjectToken(epoch)] ||
        ![observation[@"actualReceiverRuntimeClass"] isEqualToString:
            MFScenePresenterOwnerRuntimeClassToken(owner)] ||
        ![observation[@"hookTargetRelationship"] isEqualToString:
            @"owner-base"] ||
        ![observation[@"shadowTargetIntegrityValid"] boolValue] ||
        ![observation[@"shadowInvocationContinuitySafe"] boolValue] ||
        ![observation[@"shadowSceneObjectsExact"] boolValue]) {
        @synchronized (self) {
            self.shadowCapabilityRejectedCount += 1;
        }
        return NO;
    }

    NSUInteger sequence =
        [observation[@"shadowSequence"] unsignedIntegerValue];
    NSUInteger capabilitySequence =
        [observation[@"shadowCapabilitySequence"] unsignedIntegerValue];
    if (capabilitySequence != sequence || capabilitySequence < 2) {
        @synchronized (self) {
            self.shadowCapabilityRejectedCount += 1;
        }
        return NO;
    }
    SEL selector = NSSelectorFromString(MFScenePresenterOwnerSetterName);
    BOOL consumed = NO;
    @synchronized (self) {
        MFScenePresenterOwnerShadowState *state =
            [self.shadowStates objectForKey:owner];
        Method directMethod =
            MFScenePresenterOwnerDirectInstanceMethod(
                hookTargetClass, selector);
        Method runtimeMethod = class_getInstanceMethod(
            object_getClass(owner), selector);
        IMP directImplementation = directMethod == NULL ? NULL :
            method_getImplementation(directMethod);
        IMP runtimeImplementation = runtimeMethod == NULL ? NULL :
            method_getImplementation(runtimeMethod);
        consumed = state != nil && state.known && state.continuityValid &&
            sequence >= 2 && state.sequence == sequence &&
            state.lastPresenter == newPresenter &&
            state.epochObject == epoch &&
            state.capabilityObject == capability &&
            state.capabilityPreviousPresenter == previousPresenter &&
            state.capabilityNewPresenter == newPresenter &&
            state.capabilitySequence == sequence &&
            state.capabilityHookTargetClass == hookTargetClass &&
            state.capabilityHookImplementation != NULL &&
            directImplementation == state.capabilityHookImplementation &&
            runtimeImplementation == state.capabilityHookImplementation;
        if (consumed) {
            state.capabilityObject = nil;
            state.capabilityPreviousPresenter = nil;
            state.capabilityNewPresenter = nil;
            state.capabilitySequence = 0;
            state.capabilityHookTargetClass = Nil;
            state.capabilityHookImplementation = NULL;
            self.shadowCapabilityConsumedCount += 1;
        } else {
            self.shadowCapabilityRejectedCount += 1;
        }
    }
    return consumed;
}

- (void)recordNestedSetterInvocation {
    @synchronized (self) {
        self.nestedSetterInvocationCount += 1;
    }
}

- (void)recordUnsafeNestedSetterInvocation {
    @synchronized (self) {
        self.unsafeNestedSetterInvocationCount += 1;
    }
}

- (void)recordMainThreadObservation:
        (NSDictionary<NSString *, id> *)observation {
    NSAssert(NSThread.isMainThread,
             @"Presenter owner observations must be delivered on main");
    NSMutableDictionary<NSString *, id> *diagnosticObservation =
        [observation mutableCopy];
    [diagnosticObservation removeObjectForKey:@"sceneObject"];
    [diagnosticObservation removeObjectForKey:@"ownerSceneObject"];
    [diagnosticObservation removeObjectForKey:@"ownerObject"];
    [diagnosticObservation removeObjectForKey:@"oldPresenterObject"];
    [diagnosticObservation removeObjectForKey:@"newPresenterObject"];
    [diagnosticObservation removeObjectForKey:@"currentPresenterObject"];
    [diagnosticObservation
        removeObjectForKey:@"shadowPreviousPresenterObject"];
    [diagnosticObservation removeObjectForKey:@"shadowNewPresenterObject"];
    [diagnosticObservation
        removeObjectForKey:@"shadowPreviousPresenterSceneObject"];
    [diagnosticObservation removeObjectForKey:@"shadowOwnerEpochObject"];
    [diagnosticObservation removeObjectForKey:@"shadowCapabilityObject"];
    [diagnosticObservation
        removeObjectForKey:@"shadowHookTargetClassObject"];
    diagnosticObservation[@"deliveredOnMainThread"] = @YES;

    if ([diagnosticObservation[@"handoffRelevant"] boolValue]) {
        NSDictionary<NSString *, id> *preEvidence =
            [diagnosticObservation[@"prePreviousPresenterEvidence"]
                isKindOfClass:NSDictionary.class] ?
                diagnosticObservation[@"prePreviousPresenterEvidence"] : @{};
        NSDictionary<NSString *, id> *postEvidence =
            [diagnosticObservation[@"postPreviousPresenterEvidence"]
                isKindOfClass:NSDictionary.class] ?
                diagnosticObservation[@"postPreviousPresenterEvidence"] : @{};
        NSDictionary<NSString *, id> *newEvidence =
            [diagnosticObservation[@"newPresenterEvidence"]
                isKindOfClass:NSDictionary.class] ?
                diagnosticObservation[@"newPresenterEvidence"] : @{};
        NSDictionary<NSString *, id> *preView =
            [preEvidence[@"viewEvidence"] isKindOfClass:NSDictionary.class] ?
                preEvidence[@"viewEvidence"] : @{};
        NSDictionary<NSString *, id> *postView =
            [postEvidence[@"viewEvidence"] isKindOfClass:NSDictionary.class] ?
                postEvidence[@"viewEvidence"] : @{};
        NSDictionary<NSString *, id> *newView =
            [newEvidence[@"viewEvidence"] isKindOfClass:NSDictionary.class] ?
                newEvidence[@"viewEvidence"] : @{};
        NSLog(@"[MeiFlow] small-window evidence stage=presenter-handoff-setter-v148 transition=%@ owner=%@ ownerClass=%@ sequence=%@ setterMain=%@ preAlive=%d prePresenter=%@ preIdentifier=%@ preView=%@ preViewBounds=%@ preRemote=%d postAlive=%d postPresenter=%@ postView=%@ postRemote=%d newAlive=%d newPresenter=%@ newIdentifier=%@ newView=%@ newRemote=%d observerOnly=1 argumentsMutated=0 ownerStateMutated=0",
              diagnosticObservation[@"handoffTransition"] ?: @"",
              diagnosticObservation[@"ownerToken"] ?: @"",
              diagnosticObservation[@"actualReceiverRuntimeClass"] ?: @"",
              diagnosticObservation[@"shadowSequence"] ?: @0,
              diagnosticObservation[@"setterRanOnMainThread"] ?: @NO,
              [preEvidence[@"alive"] boolValue],
              preEvidence[@"presenterToken"] ?: @"",
              preEvidence[@"identifier"] ?: @"",
              preView[@"rootViewToken"] ?: @"",
              preView[@"rootBounds"] ?: @"",
              [preView[@"concreteRemoteLayerEvidence"] boolValue],
              [postEvidence[@"alive"] boolValue],
              postEvidence[@"presenterToken"] ?: @"",
              postView[@"rootViewToken"] ?: @"",
              [postView[@"concreteRemoteLayerEvidence"] boolValue],
              [newEvidence[@"alive"] boolValue],
              newEvidence[@"presenterToken"] ?: @"",
              newEvidence[@"identifier"] ?: @"",
              newView[@"rootViewToken"] ?: @"",
              [newView[@"concreteRemoteLayerEvidence"] boolValue]);
        NSLog(@"[MeiFlow] small-window evidence stage=presenter-handoff-view-v148 transition=%@ owner=%@ sequence=%@ preApplicationView=%@ preApplicationBounds=%@ preApplicationWindow=%@ preHandle=%@ preSceneIdentifier=%@ preCandidateLayers=%@ preContentsLayers=%@ postApplicationView=%@ postApplicationBounds=%@ postApplicationWindow=%@ postHandle=%@ postCandidateLayers=%@ postContentsLayers=%@ newApplicationView=%@ newApplicationBounds=%@ newHandle=%@ newSceneIdentifier=%@ newCandidateLayers=%@ newContentsLayers=%@ observerOnly=1",
              diagnosticObservation[@"handoffTransition"] ?: @"",
              diagnosticObservation[@"ownerToken"] ?: @"",
              diagnosticObservation[@"shadowSequence"] ?: @0,
              preView[@"applicationSceneViewToken"] ?: @"",
              preView[@"applicationSceneViewBounds"] ?: @"",
              preView[@"applicationSceneViewWindowToken"] ?: @"",
              preView[@"sceneHandleToken"] ?: @"",
              preView[@"sceneIdentifier"] ?: @"",
              preView[@"candidateLayerClasses"] ?: @[],
              preView[@"contentsLayerCount"] ?: @0,
              postView[@"applicationSceneViewToken"] ?: @"",
              postView[@"applicationSceneViewBounds"] ?: @"",
              postView[@"applicationSceneViewWindowToken"] ?: @"",
              postView[@"sceneHandleToken"] ?: @"",
              postView[@"candidateLayerClasses"] ?: @[],
              postView[@"contentsLayerCount"] ?: @0,
              newView[@"applicationSceneViewToken"] ?: @"",
              newView[@"applicationSceneViewBounds"] ?: @"",
              newView[@"sceneHandleToken"] ?: @"",
              newView[@"sceneIdentifier"] ?: @"",
              newView[@"candidateLayerClasses"] ?: @[],
              newView[@"contentsLayerCount"] ?: @0);
        for (NSDictionary<NSString *, id> *entry in @[
                @{ @"phase": @"pre", @"evidence": preEvidence },
                @{ @"phase": @"post", @"evidence": postEvidence },
                @{ @"phase": @"new", @"evidence": newEvidence }
            ]) {
            NSDictionary<NSString *, id> *evidence = entry[@"evidence"];
            if (![evidence[@"relevantApplicationPresenter"] boolValue]) {
                continue;
            }
            NSDictionary<NSString *, id> *viewEvidence =
                [evidence[@"viewEvidence"] isKindOfClass:NSDictionary.class] ?
                    evidence[@"viewEvidence"] : @{};
            NSLog(@"[MeiFlow] small-window evidence stage=presenter-geometry-v149 transition=%@ phase=%@ presenter=%@ identifier=%@ presentationView=%@ rootFrame=%@ rootBounds=%@ rootTransform=%@ rootWindow=%@ rootLayer=%@ rootLayerFrame=%@ rootLayerBounds=%@ rootLayerAffine=%@ applicationView=%@ applicationFrame=%@ applicationBounds=%@ applicationTransform=%@ applicationWindow=%@ firstCandidateLayer=%@ firstCandidateClass=%@ firstCandidateFrame=%@ firstCandidateBounds=%@ firstCandidateAffine=%@ candidateLayers=%@ contentsLayers=%@ concreteRemoteLayer=%d observerOnly=1 newGeometrySetterInvoked=0 ownerSetterInvoked=0 presentationViewFrameMutated=0 clientOrientationMutated=0",
                  diagnosticObservation[@"handoffTransition"] ?: @"",
                  entry[@"phase"] ?: @"",
                  evidence[@"presenterToken"] ?: @"",
                  evidence[@"identifier"] ?: @"",
                  viewEvidence[@"rootViewToken"] ?: @"",
                  viewEvidence[@"rootFrame"] ?: @"",
                  viewEvidence[@"rootBounds"] ?: @"",
                  viewEvidence[@"rootTransform"] ?: @"",
                  viewEvidence[@"rootWindowToken"] ?: @"",
                  viewEvidence[@"rootLayerToken"] ?: @"",
                  viewEvidence[@"rootLayerFrame"] ?: @"",
                  viewEvidence[@"rootLayerBounds"] ?: @"",
                  viewEvidence[@"rootLayerAffineTransform"] ?: @"",
                  viewEvidence[@"applicationSceneViewToken"] ?: @"",
                  viewEvidence[@"applicationSceneViewFrame"] ?: @"",
                  viewEvidence[@"applicationSceneViewBounds"] ?: @"",
                  viewEvidence[@"applicationSceneViewTransform"] ?: @"",
                  viewEvidence[@"applicationSceneViewWindowToken"] ?: @"",
                  viewEvidence[@"firstCandidateLayerToken"] ?: @"",
                  viewEvidence[@"firstCandidateLayerClass"] ?: @"",
                  viewEvidence[@"firstCandidateLayerFrame"] ?: @"",
                  viewEvidence[@"firstCandidateLayerBounds"] ?: @"",
                  viewEvidence[@"firstCandidateLayerAffineTransform"] ?: @"",
                  viewEvidence[@"candidateLayerClasses"] ?: @[],
                  viewEvidence[@"contentsLayerCount"] ?: @0,
                  [viewEvidence[@"concreteRemoteLayerEvidence"] boolValue]);
        }
    }

    NSLog(@"[MeiFlow] small-window presenter-owner-observer stage=setter-shadow-observed receiver=%@ receiverClass=%@ sequence=%@ knownBefore=%@ shadowOld=%@ new=%@ scene=%@ setterMain=%@ authoritative=%@ mode=%@",
          diagnosticObservation[@"ownerToken"] ?: @"",
          diagnosticObservation[@"actualReceiverRuntimeClass"] ?: @"",
          diagnosticObservation[@"shadowSequence"] ?: @0,
          diagnosticObservation[@"shadowKnownBefore"] ?: @NO,
          diagnosticObservation[@"shadowPreviousPresenterToken"] ?: @"",
          diagnosticObservation[@"shadowNewPresenterToken"] ?: @"",
          diagnosticObservation[@"sceneToken"] ?: @"",
          diagnosticObservation[@"setterRanOnMainThread"] ?: @NO,
          diagnosticObservation[@"shadowEvidenceAuthoritative"] ?: @NO,
          diagnosticObservation[@"observationMode"] ?: @"");

    MFScenePresenterOwnerObservationBlock callback = nil;
    @synchronized (self) {
        self.lastObservation = [diagnosticObservation copy];
        self.observationCount += 1;
        if ([diagnosticObservation[@"handoffRelevant"] boolValue]) {
            self.lastHandoffEvidence = [diagnosticObservation copy];
            self.handoffEvidenceCount += 1;
        }
        [self.observationHistory addObject:self.lastObservation];
        while (self.observationHistory.count >
               MFScenePresenterOwnerHistoryLimit) {
            [self.observationHistory removeObjectAtIndex:0];
        }
        callback = [self.storedObserverBlock copy];
    }
    if (callback == nil) {
        return;
    }
    @try {
        callback(observation);
    } @catch (NSException *exception) {
        @synchronized (self) {
            self.lastObserverExceptionName = exception.name ?: @"";
        }
    }
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    @synchronized (self) {
        return @{
            @"ownerClassName": MFScenePresenterOwnerClassName,
            @"selector": MFScenePresenterOwnerSetterName,
            @"expectedMethodTypes": [NSString stringWithUTF8String:
                MFScenePresenterOwnerExpectedSetterTypes],
            @"activeGetterName":
                MFScenePresenterOwnerActiveGetterName,
            @"expectedActiveGetterTypes": [NSString stringWithUTF8String:
                MFScenePresenterOwnerExpectedActiveGetterTypes],
            @"observedMethodTypes": self.observedMethodTypes ?: @"",
            @"contractDetails": self.contractDetails ?: @{},
            @"hookInstalled": @(self.hookInstalled),
            @"installAttemptCount": @(self.installAttemptCount),
            @"runtimeClassCount": @(self.runtimeClassCount),
            @"runtimeClassCopiedCount": @(self.runtimeClassCopiedCount),
            @"runtimeClassListGrowthCount":
                @(self.runtimeClassListGrowthCount),
            @"runtimeClassListGrowthDetected":
                @(self.runtimeClassListGrowthCount > 0),
            @"directSetterImplementationCount":
                @(self.directSetterImplementationCount),
            @"exactSetterContractCount":
                @(self.exactSetterContractCount),
            @"exactHookCandidateCount": @(self.exactHookCandidateCount),
            @"hookedTargetCount": @(self.hookedTargetCount),
            @"diagnosticOnlyHookedTargetCount":
                @(self.diagnosticOnlyHookedTargetCount),
            @"authoritativeSetterShadowTargetCount":
                @(self.authoritativeSetterShadowTargetCount),
            @"authoritativeTakeoverEvidenceAvailable":
                @(self.authoritativeSetterShadowTargetCount > 0),
            @"observationMode": @"setter-shadow",
            @"postInstallVerifiedTargetCount":
                @(self.postInstallVerifiedTargetCount),
            @"rejectedTargetCount": @(self.rejectedTargetCount),
            @"hookTargetDiagnosticsLimit":
                @(MFScenePresenterOwnerTargetDiagnosticsLimit),
            @"hookTargetDiagnostics": self.hookTargetDiagnostics ?: @[],
            @"targetDiagnosticsDroppedCount":
                @(self.targetDiagnosticsDroppedCount),
            @"targetDiagnosticsTruncated":
                @(self.targetDiagnosticsDroppedCount > 0),
            @"nestedSetterInvocationCount":
                @(self.nestedSetterInvocationCount),
            @"nestedSuperclassSetterInvocationCount":
                @(self.nestedSetterInvocationCount),
            @"unsafeNestedSetterInvocationCount":
                @(self.unsafeNestedSetterInvocationCount),
            @"shadowCapabilityIssuedCount":
                @(self.shadowCapabilityIssuedCount),
            @"shadowCapabilityConsumedCount":
                @(self.shadowCapabilityConsumedCount),
            @"shadowCapabilityRejectedCount":
                @(self.shadowCapabilityRejectedCount),
            @"handoffEvidenceVersion": @148,
            @"handoffEvidenceCount": @(self.handoffEvidenceCount),
            @"handoffFollowupCount": @(self.handoffFollowupCount),
            @"lastHandoffEvidence": self.lastHandoffEvidence ?: @{},
            @"observationCount": @(self.observationCount),
            @"historyLimit": @(MFScenePresenterOwnerHistoryLimit),
            @"lastObservation": self.lastObservation ?: @{},
            @"observationHistory":
                [self.observationHistory copy] ?: @[],
            @"callbackConfigured": @(self.storedObserverBlock != nil),
            @"callbackDelivery": @"main-thread-after-original-returned",
            @"lastObserverExceptionName":
                self.lastObserverExceptionName ?: @"",
            @"observerOnly": @YES,
            @"argumentsMutated": @NO,
            @"ownerStateMutated": @NO,
            @"workspaceClassificationPerformed": @NO,
            @"retainsSceneObjectsInHistory": @NO
        };
    }
}

@end
