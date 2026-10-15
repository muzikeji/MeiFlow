#import "MFSceneOwnerHandoffController.h"
#import "../../Runtime/MFVerboseLogging.h"
#import "MFOpenTimeline.h"
#import "MFSceneOwnerHandoffRuntimeProbe.h"

#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowColdBootstrapPolicy.h"
#import "MFSceneTaskLifecycleBridge.h"
#if !defined(MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY)
#import "MFSceneExecutionLease.h"
#import "MFScenePresentationLease.h"
#import "MFSceneSurfaceHandoff.h"
#import "MFSceneSurfaceHandoffRegistry.h"
#import <QuartzCore/QuartzCore.h>
#else
@class MFSceneSurfaceHandoff;
#endif

#import <CoreGraphics/CoreGraphics.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <float.h>
#include <math.h>
#import <stdio.h>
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

static NSString *const MFSceneOwnerHandoffClassName =
    @"_UIScenePresenterOwner";
static NSString *const MFSceneOwnerHandoffSetterName =
    @"_setActivePrioritizedPresenter:";
static NSString *const MFSceneOwnerHandoffActiveGetterName =
    @"_activePrioritizedPresenter";
static const char *const MFSceneOwnerHandoffExpectedSetterTypes =
    "v24@0:8@16";
static const char *const MFSceneOwnerHandoffExpectedActiveGetterTypes =
    "@16@0:8";
static const NSUInteger MFSceneOwnerHandoffHistoryLimit = 32;
static const NSUInteger MFSceneOwnerHandoffTargetDiagnosticsLimit = 64;
static const NSTimeInterval
    MFSceneOwnerHandoffLayerTargetRetentionSecondsV153 = 30.0;
static const NSTimeInterval
    MFSceneOwnerHandoffInactivePresenterRetentionSecondsV154 = 30.0;

typedef void (*MFSceneOwnerHandoffSetterImplementation)(
    id owner,
    SEL selector,
    id newPresenter
);

static __weak MFSceneOwnerHandoffController *
    MFSceneOwnerHandoffControllerInstance = nil;
static _Thread_local NSUInteger MFSceneOwnerHandoffHookDepth = 0;
static _Thread_local void *MFSceneOwnerHandoffOutermostOwnerToken = NULL;
static _Thread_local void *MFSceneOwnerHandoffOutermostPresenterToken = NULL;
static _Thread_local void *MFSceneOwnerHandoffOutermostTargetClass = NULL;
static _Thread_local BOOL MFSceneOwnerHandoffOutermostContinuityUnsafe = NO;

@interface MFSceneOwnerHandoffHookTarget : NSObject

@property (nonatomic, assign) Class targetClass;
@property (nonatomic, copy) NSString *className;
@property (nonatomic, copy) NSString *relationship;
@property (nonatomic, assign)
    MFSceneOwnerHandoffSetterImplementation originalSetter;
@property (nonatomic, assign) IMP hookImplementation;

@end

@implementation MFSceneOwnerHandoffHookTarget
@end

@interface MFSceneOwnerHandoffWeakBox : NSObject
@property (nonatomic, weak, nullable) id object;
@end

@implementation MFSceneOwnerHandoffWeakBox
@end

@interface MFSceneOwnerHandoffShadowState : NSObject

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

@implementation MFSceneOwnerHandoffShadowState
@end

static NSDictionary<NSString *, NSNumber *> *
MFSceneOwnerHandoffSetterContractDetails(Method method) {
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
        returnIsVoid = MFSceneOwnerHandoffRuntimeUnqualifiedType(returnType) == 'v';
        free(returnType);
    }
    if (argumentCountMatches) {
        char *selfType = method_copyArgumentType(method, 0);
        char *commandType = method_copyArgumentType(method, 1);
        char *presenterType = method_copyArgumentType(method, 2);
        selfIsObject = MFSceneOwnerHandoffRuntimeUnqualifiedType(selfType) == '@';
        commandIsSelector =
            MFSceneOwnerHandoffRuntimeUnqualifiedType(commandType) == ':';
        presenterIsObject =
            MFSceneOwnerHandoffRuntimeUnqualifiedType(presenterType) == '@';
        free(selfType);
        free(commandType);
        free(presenterType);
    }
    BOOL fullTypesMatch = types != NULL &&
        strcmp(types, MFSceneOwnerHandoffExpectedSetterTypes) == 0;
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

static BOOL MFSceneOwnerHandoffSetterContract(Method method) {
    NSDictionary<NSString *, NSNumber *> *details =
        MFSceneOwnerHandoffSetterContractDetails(method);
    for (NSNumber *value in details.allValues) {
        if (!value.boolValue) {
            return NO;
        }
    }
    return YES;
}

#if defined(MF_SCENE_OWNER_HANDOFF_CONTROLLER_ENABLE_TEST_API)
BOOL MFSceneOwnerHandoffSetterContractForTesting(Method method) {
    return MFSceneOwnerHandoffSetterContract(method);
}
#endif

static BOOL MFSceneOwnerHandoffObjectGetterContract(Method method) {
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    char *selfType = method_copyArgumentType(method, 0);
    char *commandType = method_copyArgumentType(method, 1);
    BOOL safe = MFSceneOwnerHandoffRuntimeUnqualifiedType(returnType) == '@' &&
        MFSceneOwnerHandoffRuntimeUnqualifiedType(selfType) == '@' &&
        MFSceneOwnerHandoffRuntimeUnqualifiedType(commandType) == ':';
    free(returnType);
    free(selfType);
    free(commandType);
    return safe;
}

static BOOL MFSceneOwnerHandoffActiveGetterContract(Method method) {
    const char *types = method == NULL ? NULL :
        method_getTypeEncoding(method);
    return method != NULL && types != NULL &&
        method_getNumberOfArguments(method) == 2 &&
        strcmp(types, MFSceneOwnerHandoffExpectedActiveGetterTypes) == 0;
}

#if defined(MF_SCENE_OWNER_HANDOFF_CONTROLLER_ENABLE_TEST_API)
BOOL MFSceneOwnerHandoffActiveGetterContractForTesting(Method method) {
    return MFSceneOwnerHandoffActiveGetterContract(method);
}
#endif

static id MFSceneOwnerHandoffObjectGetter(id object,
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
        *typesOut = MFSceneOwnerHandoffRuntimeMethodTypes(method);
    }
    if (!MFSceneOwnerHandoffObjectGetterContract(method)) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        return sendObject(object, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static BOOL MFSceneOwnerHandoffRectValue(id object,
                                          NSString *selectorName,
                                          CGRect *valueOut,
                                          NSString **typesOut) {
    if (typesOut != NULL) {
        *typesOut = @"";
    }
    if (valueOut != NULL) {
        *valueOut = (CGRect){
            .origin = {0.0, 0.0},
            .size = {0.0, 0.0}
        };
    }
    if (object == nil || selectorName.length == 0) {
        return NO;
    }
    SEL selector = NSSelectorFromString(selectorName);
    Method method = class_getInstanceMethod([object class], selector);
    NSString *types = MFSceneOwnerHandoffRuntimeMethodTypes(method);
    if (typesOut != NULL) {
        *typesOut = types;
    }
    char *returnType = method == NULL ? NULL : method_copyReturnType(method);
    BOOL safe = method != NULL && method_getNumberOfArguments(method) == 2 &&
        returnType != NULL && strstr(returnType, "CGRect") != NULL;
    free(returnType);
    if (!safe) {
        return NO;
    }
    @try {
        CGRect (*sendRect)(id, SEL) = (void *)objc_msgSend;
        CGRect value = sendRect(object, selector);
        if (valueOut != NULL) {
            *valueOut = value;
        }
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static NSString *MFSceneOwnerHandoffRectGetter(id object,
                                                 NSString *selectorName,
                                                 NSString **typesOut) {
    CGRect value = (CGRect){
        .origin = {0.0, 0.0},
        .size = {0.0, 0.0}
    };
    if (!MFSceneOwnerHandoffRectValue(
            object, selectorName, &value, typesOut)) {
        return @"";
    }
    return [NSString stringWithFormat:
        @"{{%.3f,%.3f},{%.3f,%.3f}}",
        value.origin.x, value.origin.y,
        value.size.width, value.size.height];
}

static NSString *MFSceneOwnerHandoffAffineTransformGetter(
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
    NSString *types = MFSceneOwnerHandoffRuntimeMethodTypes(method);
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

static NSDictionary<NSString *, id> *
MFSceneOwnerHandoffIntegerGetterEvidenceV152(
    id object,
    NSString *selectorName
) {
    if (object == nil || selectorName.length == 0) {
        return @{ @"available": @NO, @"types": @"" };
    }
    Method method = class_getInstanceMethod(
        [object class], NSSelectorFromString(selectorName)
    );
    NSString *types = MFSceneOwnerHandoffRuntimeMethodTypes(method);
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return @{ @"available": @NO, @"types": types ?: @"" };
    }
    char *returnType = method_copyReturnType(method);
    char type = returnType == NULL ? '\0' : returnType[0];
    free(returnType);
    SEL selector = NSSelectorFromString(selectorName);
    unsigned long long value = 0;
    BOOL available = YES;
    @try {
        switch (type) {
            case 'c': {
                char (*send)(id, SEL) = (void *)objc_msgSend;
                value = (unsigned long long)send(object, selector);
                break;
            }
            case 'C':
            case 'B': {
                unsigned char (*send)(id, SEL) = (void *)objc_msgSend;
                value = send(object, selector);
                break;
            }
            case 's': {
                short (*send)(id, SEL) = (void *)objc_msgSend;
                value = (unsigned long long)send(object, selector);
                break;
            }
            case 'S': {
                unsigned short (*send)(id, SEL) = (void *)objc_msgSend;
                value = send(object, selector);
                break;
            }
            case 'i': {
                int (*send)(id, SEL) = (void *)objc_msgSend;
                value = (unsigned long long)send(object, selector);
                break;
            }
            case 'I': {
                unsigned int (*send)(id, SEL) = (void *)objc_msgSend;
                value = send(object, selector);
                break;
            }
            case 'l': {
                long (*send)(id, SEL) = (void *)objc_msgSend;
                value = (unsigned long long)send(object, selector);
                break;
            }
            case 'L': {
                unsigned long (*send)(id, SEL) = (void *)objc_msgSend;
                value = send(object, selector);
                break;
            }
            case 'q': {
                long long (*send)(id, SEL) = (void *)objc_msgSend;
                value = (unsigned long long)send(object, selector);
                break;
            }
            case 'Q': {
                unsigned long long (*send)(id, SEL) =
                    (void *)objc_msgSend;
                value = send(object, selector);
                break;
            }
            default:
                available = NO;
                break;
        }
    } @catch (__unused NSException *exception) {
        available = NO;
    }
    return available ? @{
        @"available": @YES,
        @"types": types ?: @"",
        @"value": @(value)
    } : @{
        @"available": @NO,
        @"types": types ?: @""
    };
}

static NSDictionary<NSString *, id> *
MFSceneOwnerHandoffLayerContextEvidenceV152(id layer) {
    NSMutableDictionary<NSString *, id> *integerGetters =
        [NSMutableDictionary dictionary];
    for (NSString *selectorName in @[
            @"contextId", @"contextID", @"sourceContextId",
            @"sourceContextID", @"hostContextId", @"hostContextID"
        ]) {
        integerGetters[selectorName] =
            MFSceneOwnerHandoffIntegerGetterEvidenceV152(
                layer, selectorName
            );
    }
    NSMutableDictionary<NSString *, id> *objectGetters =
        [NSMutableDictionary dictionary];
    for (NSString *selectorName in @[
            @"context", @"sourceContext", @"hostContext"
        ]) {
        NSString *types = @"";
        id value = MFSceneOwnerHandoffObjectGetter(
            layer, selectorName, &types
        );
        objectGetters[selectorName] = @{
            @"available": @(types.length > 0),
            @"types": types ?: @"",
            @"valueToken": MFSceneOwnerHandoffRuntimeObjectToken(value),
            @"valueClass": MFSceneOwnerHandoffRuntimeClassToken(value)
        };
    }
    return @{
        @"layerToken": MFSceneOwnerHandoffRuntimeObjectToken(layer),
        @"layerClass": MFSceneOwnerHandoffRuntimeClassToken(layer),
        @"frame": MFSceneOwnerHandoffRectGetter(
            layer, @"frame", NULL),
        @"bounds": MFSceneOwnerHandoffRectGetter(
            layer, @"bounds", NULL),
        @"integerGetters": [integerGetters copy],
        @"objectGetters": [objectGetters copy],
        @"readOnly": @YES,
        @"targetFactoryInvoked": @NO,
        @"layerTargetConstructed": @NO
    };
}

static NSString *MFSceneOwnerHandoffClassHierarchyV153(Class candidate) {
    NSMutableArray<NSString *> *entries = [NSMutableArray array];
    for (Class current = candidate;
         current != Nil && entries.count < 10;
         current = class_getSuperclass(current)) {
        [entries addObject:NSStringFromClass(current) ?: @""];
    }
    return [entries componentsJoinedByString:@">"];
}

static CGRect MFSceneOwnerHandoffRectFromStringV153(NSString *value) {
    if (![value isKindOfClass:NSString.class] || value.length == 0) {
        return (CGRect){0};
    }
    double x = 0.0;
    double y = 0.0;
    double width = 0.0;
    double height = 0.0;
    int count = sscanf(
        value.UTF8String,
        "{{%lf,%lf},{%lf,%lf}}",
        &x, &y, &width, &height
    );
    return count == 4 ? (CGRect){
        .origin = { x, y },
        .size = { width, height }
    } : (CGRect){0};
}

static NSString *MFSceneOwnerHandoffTargetMethodsV153(Class candidate) {
    if (candidate == Nil) {
        return @"";
    }
    unsigned int count = 0;
    Method *methods = class_copyMethodList(candidate, &count);
    NSMutableArray<NSString *> *entries = [NSMutableArray array];
    for (unsigned int index = 0;
         index < count && entries.count < 32;
         index += 1) {
        SEL selector = method_getName(methods[index]);
        NSString *name = selector == NULL ? @"" :
            NSStringFromSelector(selector);
        NSString *lower = name.lowercaseString;
        if (![lower containsString:@"context"] &&
            ![lower containsString:@"target"] &&
            ![lower containsString:@"scene"] &&
            ![lower containsString:@"layer"] &&
            ![lower containsString:@"identifier"] &&
            ![lower containsString:@"equal"] &&
            ![lower containsString:@"hash"]) {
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

static NSString *MFSceneOwnerHandoffTargetIvarsV153(Class candidate) {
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
        NSString *lower = name.lowercaseString;
        if (![lower containsString:@"context"] &&
            ![lower containsString:@"target"] &&
            ![lower containsString:@"scene"] &&
            ![lower containsString:@"layer"] &&
            ![lower containsString:@"identifier"]) {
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

static NSDictionary<NSString *, id> *
MFSceneOwnerHandoffLayerTargetEvidenceV153(id target) {
    NSMutableDictionary<NSString *, id> *integerGetters =
        [NSMutableDictionary dictionary];
    for (NSString *selectorName in @[
            @"contextId", @"contextID", @"sourceContextId",
            @"sourceContextID", @"hostContextId", @"hostContextID"
        ]) {
        integerGetters[selectorName] =
            MFSceneOwnerHandoffIntegerGetterEvidenceV152(
                target, selectorName
            );
    }
    NSMutableDictionary<NSString *, id> *objectGetters =
        [NSMutableDictionary dictionary];
    for (NSString *selectorName in @[
            @"context", @"sourceContext", @"hostContext", @"scene",
            @"layerTarget"
        ]) {
        NSString *types = @"";
        id value = MFSceneOwnerHandoffObjectGetter(
            target, selectorName, &types
        );
        objectGetters[selectorName] = @{
            @"available": @(types.length > 0),
            @"types": types ?: @"",
            @"valueToken": MFSceneOwnerHandoffRuntimeObjectToken(value),
            @"valueClass": MFSceneOwnerHandoffRuntimeClassToken(value)
        };
    }
    return @{
        @"targetPresent": @(target != nil),
        @"targetToken": MFSceneOwnerHandoffRuntimeObjectToken(target),
        @"targetClass": MFSceneOwnerHandoffRuntimeClassToken(target),
        @"hierarchy": MFSceneOwnerHandoffClassHierarchyV153(
            [target class]),
        @"methods": MFSceneOwnerHandoffTargetMethodsV153(
            [target class]),
        @"ivars": MFSceneOwnerHandoffTargetIvarsV153([target class]),
        @"integerGetters": [integerGetters copy],
        @"objectGetters": [objectGetters copy],
        @"readOnly": @YES,
        @"layerTargetPresenterInvoked": @NO
    };
}

static id MFSceneOwnerHandoffCreateRetainedLayerTargetV153(
    uint32_t contextId,
    NSString **factoryClassOut,
    NSString **factoryTypesOut,
    NSString **exceptionNameOut,
    NSString **exceptionReasonOut
) {
    Class factoryClass = NSClassFromString(@"UISceneLayerTargetFactory");
    SEL selector = NSSelectorFromString(@"targetForContextID:");
    Method method = factoryClass == Nil ? NULL :
        class_getClassMethod(factoryClass, selector);
    NSString *types = MFSceneOwnerHandoffRuntimeMethodTypes(method);
    if (factoryClassOut != NULL) {
        *factoryClassOut = factoryClass == Nil ? @"" :
            NSStringFromClass(factoryClass);
    }
    if (factoryTypesOut != NULL) {
        *factoryTypesOut = types ?: @"";
    }
    if (![types isEqualToString:@"@20@0:8I16"] || contextId == 0) {
        return nil;
    }
    @try {
        id (*sendTarget)(id, SEL, unsigned int) =
            (void *)objc_msgSend;
        return sendTarget(
            factoryClass, selector, (unsigned int)contextId
        );
    } @catch (NSException *exception) {
        if (exceptionNameOut != NULL) {
            *exceptionNameOut = exception.name ?: @"";
        }
        if (exceptionReasonOut != NULL) {
            *exceptionReasonOut = exception.reason ?: @"";
        }
        return nil;
    }
}

static NSDictionary<NSString *, id> *
MFSceneOwnerHandoffInactivePresenterEvidenceV154(id presenter) {
    NSString *identifierTypes = @"";
    id identifier = MFSceneOwnerHandoffObjectGetter(
        presenter, @"identifier", &identifierTypes
    );
    NSString *sceneTypes = @"";
    id scene = MFSceneOwnerHandoffObjectGetter(
        presenter, @"scene", &sceneTypes
    );
    NSString *targetTypes = @"";
    id layerTarget = MFSceneOwnerHandoffObjectGetter(
        presenter, @"layerTarget", &targetTypes
    );
    NSString *presentationViewTypes = @"";
    id presentationView = MFSceneOwnerHandoffObjectGetter(
        presenter, @"presentationView", &presentationViewTypes
    );
    Class presenterClass = [presenter class];
    return @{
        @"presenterPresent": @(presenter != nil),
        @"presenterToken": MFSceneOwnerHandoffRuntimeObjectToken(presenter),
        @"presenterClass": MFSceneOwnerHandoffRuntimeClassToken(presenter),
        @"hierarchy": MFSceneOwnerHandoffClassHierarchyV153(
            presenterClass),
        @"identifier": [identifier isKindOfClass:NSString.class] ?
            identifier : @"",
        @"identifierTypes": identifierTypes ?: @"",
        @"sceneToken": MFSceneOwnerHandoffRuntimeObjectToken(scene),
        @"sceneClass": MFSceneOwnerHandoffRuntimeClassToken(scene),
        @"sceneTypes": sceneTypes ?: @"",
        @"layerTargetToken": MFSceneOwnerHandoffRuntimeObjectToken(layerTarget),
        @"layerTargetClass": MFSceneOwnerHandoffRuntimeClassToken(layerTarget),
        @"layerTargetTypes": targetTypes ?: @"",
        @"presentationViewGetterInvoked": @(presenter != nil),
        @"presentationViewToken":
            MFSceneOwnerHandoffRuntimeObjectToken(presentationView),
        @"presentationViewClass":
            MFSceneOwnerHandoffRuntimeClassToken(presentationView),
        @"presentationViewBounds": MFSceneOwnerHandoffRectGetter(
            presentationView, @"bounds", NULL),
        @"presentationViewTypes": presentationViewTypes ?: @"",
        @"activateTypes": MFSceneOwnerHandoffRuntimeMethodTypes(
            class_getInstanceMethod(
                presenterClass, sel_registerName("activate"))),
        @"modifyPresentationContextTypes":
            MFSceneOwnerHandoffRuntimeMethodTypes(class_getInstanceMethod(
                presenterClass,
                sel_registerName("modifyPresentationContext:"))),
        @"deactivateTypes": MFSceneOwnerHandoffRuntimeMethodTypes(
            class_getInstanceMethod(
                presenterClass, sel_registerName("deactivate"))),
        @"invalidateTypes": MFSceneOwnerHandoffRuntimeMethodTypes(
            class_getInstanceMethod(
                presenterClass, sel_registerName("invalidate"))),
        @"methods": MFSceneOwnerHandoffTargetMethodsV153(
            presenterClass),
        @"ivars": MFSceneOwnerHandoffTargetIvarsV153(presenterClass)
    };
}

static BOOL MFSceneOwnerHandoffMatchLayerTargetV157(
    id target,
    id layer,
    NSString **typesOut,
    BOOL *invokedOut,
    NSString **exceptionNameOut,
    NSString **exceptionReasonOut
) {
    if (typesOut != NULL) {
        *typesOut = @"";
    }
    if (invokedOut != NULL) {
        *invokedOut = NO;
    }
    if (target == nil || layer == nil) {
        return NO;
    }
    SEL selector = sel_registerName("matchesLayer:");
    Method method = class_getInstanceMethod([target class], selector);
    NSString *types = MFSceneOwnerHandoffRuntimeMethodTypes(method);
    if (typesOut != NULL) {
        *typesOut = types ?: @"";
    }
    if (![types isEqualToString:@"B24@0:8@16"]) {
        return NO;
    }
    @try {
        BOOL (*sendMatch)(id, SEL, id) = (void *)objc_msgSend;
        if (invokedOut != NULL) {
            *invokedOut = YES;
        }
        return sendMatch(target, selector, layer);
    } @catch (NSException *exception) {
        if (exceptionNameOut != NULL) {
            *exceptionNameOut = exception.name ?: @"";
        }
        if (exceptionReasonOut != NULL) {
            *exceptionReasonOut = exception.reason ?: @"";
        }
        return NO;
    }
}

static BOOL MFSceneOwnerHandoffSendVoidExactV162(
    id presenter,
    const char *selectorName,
    NSString **typesOut,
    BOOL *invokedOut,
    NSString **exceptionNameOut,
    NSString **exceptionReasonOut
) {
    if (typesOut != NULL) {
        *typesOut = @"";
    }
    if (invokedOut != NULL) {
        *invokedOut = NO;
    }
    if (presenter == nil || selectorName == NULL) {
        return NO;
    }
    SEL selector = sel_registerName(selectorName);
    Method method = class_getInstanceMethod([presenter class], selector);
    NSString *types = MFSceneOwnerHandoffRuntimeMethodTypes(method);
    if (typesOut != NULL) {
        *typesOut = types ?: @"";
    }
    if (![types isEqualToString:@"v16@0:8"]) {
        return NO;
    }
    @try {
        void (*sendVoid)(id, SEL) = (void *)objc_msgSend;
        if (invokedOut != NULL) {
            *invokedOut = YES;
        }
        sendVoid(presenter, selector);
        return YES;
    } @catch (NSException *exception) {
        if (exceptionNameOut != NULL) {
            *exceptionNameOut = exception.name ?: @"";
        }
        if (exceptionReasonOut != NULL) {
            *exceptionReasonOut = exception.reason ?: @"";
        }
        return NO;
    }
}

static id MFSceneOwnerHandoffCreateInactiveLayerPresenterV154(
    id presentationManager,
    id layerTarget,
    NSString *identifier,
    NSString **managerClassOut,
    NSString **createTypesOut,
    BOOL *createInvokedOut,
    NSString **exceptionNameOut,
    NSString **exceptionReasonOut
) {
    if (createInvokedOut != NULL) {
        *createInvokedOut = NO;
    }
    Class managerClass = [presentationManager class];
    SEL selector = NSSelectorFromString(@"createPresenterForLayerTarget:identifier:");
    Method method = class_getInstanceMethod(managerClass, selector);
    NSString *types = MFSceneOwnerHandoffRuntimeMethodTypes(method);
    if (managerClassOut != NULL) {
        *managerClassOut = MFSceneOwnerHandoffRuntimeClassToken(
            presentationManager);
    }
    if (createTypesOut != NULL) {
        *createTypesOut = types ?: @"";
    }
    if (presentationManager == nil || layerTarget == nil ||
        identifier.length == 0 ||
        ![types isEqualToString:@"@32@0:8@16@24"]) {
        return nil;
    }
    @try {
        id (*sendCreate)(id, SEL, id, id) = (void *)objc_msgSend;
        if (createInvokedOut != NULL) {
            *createInvokedOut = YES;
        }
        return sendCreate(
            presentationManager, selector, layerTarget, identifier
        );
    } @catch (NSException *exception) {
        if (exceptionNameOut != NULL) {
            *exceptionNameOut = exception.name ?: @"";
        }
        if (exceptionReasonOut != NULL) {
            *exceptionReasonOut = exception.reason ?: @"";
        }
        return nil;
    }
}

// Whole-Scene presenter for a structurally verified multi-context App. This is
// the same native factory SpringBoard and the direct-existing route use; the
// presenter hosts every App context instead of one targeted context (356).
static id MFSceneOwnerHandoffCreateWholeScenePresenterV356(
    id presentationManager,
    NSString *identifier,
    NSString **createTypesOut,
    BOOL *createInvokedOut,
    NSString **exceptionNameOut,
    NSString **exceptionReasonOut
) {
    if (createInvokedOut != NULL) {
        *createInvokedOut = NO;
    }
    SEL selector = NSSelectorFromString(@"createPresenterWithIdentifier:");
    Method method = class_getInstanceMethod([presentationManager class], selector);
    NSString *types = MFSceneOwnerHandoffRuntimeMethodTypes(method);
    if (createTypesOut != NULL) {
        *createTypesOut = types ?: @"";
    }
    if (presentationManager == nil || identifier.length == 0 ||
        ![types isEqualToString:@"@24@0:8@16"]) {
        return nil;
    }
    @try {
        id (*sendCreate)(id, SEL, id) = (void *)objc_msgSend;
        if (createInvokedOut != NULL) {
            *createInvokedOut = YES;
        }
        return sendCreate(presentationManager, selector, identifier);
    } @catch (NSException *exception) {
        if (exceptionNameOut != NULL) {
            *exceptionNameOut = exception.name ?: @"";
        }
        if (exceptionReasonOut != NULL) {
            *exceptionReasonOut = exception.reason ?: @"";
        }
        return nil;
    }
}

static BOOL MFSceneOwnerHandoffInvalidateInactivePresenterV154(
    id presenter,
    NSString **invalidateTypesOut,
    BOOL *invalidateInvokedOut,
    NSString **exceptionNameOut,
    NSString **exceptionReasonOut
) {
    if (invalidateInvokedOut != NULL) {
        *invalidateInvokedOut = NO;
    }
    SEL selector = sel_registerName("invalidate");
    Method method = presenter == nil ? NULL :
        class_getInstanceMethod([presenter class], selector);
    NSString *types = MFSceneOwnerHandoffRuntimeMethodTypes(method);
    if (invalidateTypesOut != NULL) {
        *invalidateTypesOut = types ?: @"";
    }
    if (presenter == nil || ![types isEqualToString:@"v16@0:8"]) {
        return NO;
    }
    @try {
        void (*sendInvalidate)(id, SEL) = (void *)objc_msgSend;
        if (invalidateInvokedOut != NULL) {
            *invalidateInvokedOut = YES;
        }
        sendInvalidate(presenter, selector);
        return YES;
    } @catch (NSException *exception) {
        if (exceptionNameOut != NULL) {
            *exceptionNameOut = exception.name ?: @"";
        }
        if (exceptionReasonOut != NULL) {
            *exceptionReasonOut = exception.reason ?: @"";
        }
        return NO;
    }
}

static BOOL MFSceneOwnerHandoffClassNameContains(
    id object,
    NSArray<NSString *> *fragments
) {
    NSString *className = MFSceneOwnerHandoffRuntimeClassToken(object);
    for (NSString *fragment in fragments) {
        if ([className rangeOfString:fragment
                             options:NSCaseInsensitiveSearch].location !=
                NSNotFound) {
            return YES;
        }
    }
    return NO;
}

// SpringBoard hosts the out-of-process keyboard inside the App Scene's
// presentation view through `_UIKeyboardLayerHostView`. That host is not App
// content: counting it turned every App that had shown a keyboard into an
// unverifiable multi-layer source, so fullscreen -> Mini timed out (355).
static BOOL MFSceneOwnerHandoffIsKeyboardHostViewV355(id view) {
    return [MFSceneOwnerHandoffRuntimeClassToken(view)
        containsString:@"KeyboardLayerHost"];
}

static NSArray *MFSceneOwnerHandoffLayerHostCandidatesExcludingKeyboardV355(
    id rootView, NSUInteger *excludedKeyboardHostsOut
) {
    if (excludedKeyboardHostsOut != NULL) {
        *excludedKeyboardHostsOut = 0;
    }
    if (rootView == nil) {
        return @[];
    }
    static NSUInteger const maximumViews = 64;
    static NSUInteger const maximumLayers = 128;
    static NSUInteger const maximumCandidates = 12;
    NSMutableArray *pendingViews = [NSMutableArray arrayWithObject:rootView];
    NSMutableArray *pendingLayers = [NSMutableArray array];
    NSHashTable *visitedLayers = [NSHashTable hashTableWithOptions:
        NSPointerFunctionsObjectPointerPersonality];
    NSMutableArray *candidates = [NSMutableArray array];
    NSUInteger viewCount = 0;
    NSUInteger layerCount = 0;
    NSUInteger excludedKeyboardHosts = 0;
    while (pendingViews.count > 0 && viewCount < maximumViews) {
        id view = pendingViews.firstObject;
        [pendingViews removeObjectAtIndex:0];
        viewCount += 1;
        id layer = MFSceneOwnerHandoffObjectGetter(view, @"layer", NULL);
        if (MFSceneOwnerHandoffIsKeyboardHostViewV355(view)) {
            // Marking the keyboard layer visited removes its whole layer
            // subtree, including when it is reached as a parent's sublayer.
            if (layer != nil) {
                [visitedLayers addObject:layer];
            }
            excludedKeyboardHosts += 1;
            continue;
        }
        if (layer != nil && ![visitedLayers containsObject:layer]) {
            [pendingLayers addObject:layer];
        }
        id subviews = MFSceneOwnerHandoffObjectGetter(
            view, @"subviews", NULL
        );
        if ([subviews isKindOfClass:NSArray.class]) {
            [pendingViews addObjectsFromArray:subviews];
        }
    }
    while (pendingLayers.count > 0 && layerCount < maximumLayers &&
           candidates.count < maximumCandidates) {
        id layer = pendingLayers.firstObject;
        [pendingLayers removeObjectAtIndex:0];
        if ([visitedLayers containsObject:layer]) {
            continue;
        }
        [visitedLayers addObject:layer];
        layerCount += 1;
        if ([MFSceneOwnerHandoffRuntimeClassToken(layer)
                containsString:@"LayerHost"]) {
            [candidates addObject:layer];
        }
        id sublayers = MFSceneOwnerHandoffObjectGetter(
            layer, @"sublayers", NULL
        );
        if ([sublayers isKindOfClass:NSArray.class]) {
            for (id sublayer in sublayers) {
                if (sublayer != nil &&
                    ![visitedLayers containsObject:sublayer]) {
                    [pendingLayers addObject:sublayer];
                }
            }
        }
    }
    if (excludedKeyboardHostsOut != NULL) {
        *excludedKeyboardHostsOut = excludedKeyboardHosts;
    }
    return [candidates copy];
}

static NSArray *MFSceneOwnerHandoffLayerHostCandidatesV157(id rootView) {
    return MFSceneOwnerHandoffLayerHostCandidatesExcludingKeyboardV355(
        rootView, NULL);
}

// A type-checked double getter (FBSceneLayer `level`): `availableOut` is NO
// unless the selector exists, takes no arguments and returns a double.
static double MFSceneOwnerHandoffDoubleGetterV393(id object, NSString *selectorName, BOOL *availableOut) {
    if (availableOut != NULL) *availableOut = NO;
    if (object == nil || selectorName.length == 0) return 0.0;
    SEL selector = NSSelectorFromString(selectorName);
    Method method = class_getInstanceMethod([object class], selector);
    if (method == NULL || method_getNumberOfArguments(method) != 2) return 0.0;
    char *returnType = method_copyReturnType(method);
    BOOL isDouble = returnType != NULL && returnType[0] == 'd' && returnType[1] == '\0';
    free(returnType);
    if (!isDouble) return 0.0;
    double value = 0.0;
    @try {
        double (*send)(id, SEL) = (void *)objc_msgSend;
        value = send(object, selector);
        if (availableOut != NULL) *availableOut = YES;
    } @catch (__unused NSException *exception) {
        value = 0.0;
    }
    return value;
}

#if defined(MF_SCENE_OWNER_HANDOFF_CONTROLLER_ENABLE_TEST_API)
NSArray *MFSceneOwnerHandoffLayerHostCandidatesForTesting(
    id rootView, NSUInteger *excludedKeyboardHosts
) {
    return MFSceneOwnerHandoffLayerHostCandidatesExcludingKeyboardV355(
        rootView, excludedKeyboardHosts);
}
#endif

static NSDictionary<NSString *, id> *
MFSceneOwnerHandoffHostContextGetterEvidenceV157(id layer) {
    for (NSString *selectorName in @[
            @"contextId", @"contextID", @"sourceContextId",
            @"sourceContextID", @"hostContextId", @"hostContextID"
        ]) {
        NSDictionary<NSString *, id> *evidence =
            MFSceneOwnerHandoffIntegerGetterEvidenceV152(
                layer, selectorName
            );
        if ([evidence[@"available"] boolValue]) {
            return @{
                @"name": selectorName,
                @"available": @YES,
                @"types": evidence[@"types"] ?: @"",
                @"value": evidence[@"value"] ?: @0
            };
        }
    }
    return @{
        @"name": @"",
        @"available": @NO,
        @"types": @"",
        @"value": @0
    };
}

// Preserve the native presenter's complete layer selection. A video App may
// own several full-size contexts; a single cached context is not the App.
static id MFSceneOwnerHandoffNativeLayerTarget(
    id presenter, id scene, uint32_t *representativeContextOut,
    NSDictionary **detailsOut
) {
    if (representativeContextOut) *representativeContextOut = 0;
    if (detailsOut) *detailsOut = @{@"valid":@NO, @"reason":@"native-source-unavailable"};
    if (presenter == nil || scene == nil ||
        MFSceneOwnerHandoffObjectGetter(presenter, @"scene", NULL) != scene) return nil;
    id target = MFSceneOwnerHandoffObjectGetter(presenter, @"layerTarget", NULL);
    id view = MFSceneOwnerHandoffObjectGetter(presenter, @"presentationView", NULL);
    NSArray *hosts = MFSceneOwnerHandoffLayerHostCandidatesV157(view);
    id manager = MFSceneOwnerHandoffObjectGetter(scene, @"layerManager", NULL);
    id layers = MFSceneOwnerHandoffObjectGetter(manager, @"layers", NULL);
    NSMutableArray<NSString *> *hostClasses = [NSMutableArray array];
    for (id host in hosts) {
        if (hostClasses.count >= 12) break;
        [hostClasses addObject:NSStringFromClass([host class]) ?: @""];
    }
    if (detailsOut) *detailsOut = @{@"valid":@NO, @"reason":@"native-source-unavailable", @"sourceHostCount":@(hosts.count),
        @"sourceHostClasses":[hostClasses copy], @"layerTargetAvailable":@(target != nil),
        @"sceneLayersEnumerable":@([layers conformsToProtocol:@protocol(NSFastEnumeration)])};
    if (target == nil || hosts.count == 0 || hosts.count >= 12 ||
        ![layers conformsToProtocol:@protocol(NSFastEnumeration)]) return nil;
    NSMutableSet<NSNumber *> *sourceIDs = [NSMutableSet set];
    BOOL complete = YES;
    for (id host in hosts) {
        NSDictionary *e = MFSceneOwnerHandoffIntegerGetterEvidenceV152(host, @"contextId");
        if (![e[@"available"] boolValue] || ![e[@"types"] isEqual:@"I16@0:8"]) {complete=NO;break;}
        uint32_t value = [e[@"value"] unsignedIntValue];
        if (value > 0) [sourceIDs addObject:@(value)];
    }
    NSMutableSet<NSNumber *> *matchedIDs = [NSMutableSet set];
    NSUInteger inspected = 0, matchedPositiveLayers = 0;
    for (id layer in layers) {
        if (++inspected > 16) {complete=NO;break;}
        NSDictionary *e = MFSceneOwnerHandoffIntegerGetterEvidenceV152(layer, @"contextID");
        if (![e[@"available"] boolValue] || ![e[@"types"] isEqual:@"I16@0:8"]) {complete=NO;break;}
        BOOL invoked = NO;
        NSString *exception = @"";
        BOOL matched = MFSceneOwnerHandoffMatchLayerTargetV157(target, layer, NULL, &invoked, &exception, NULL);
        if (!invoked || exception.length > 0) {complete=NO;break;}
        uint32_t value = [e[@"value"] unsignedIntValue];
        if (matched && value > 0) {matchedPositiveLayers++;[matchedIDs addObject:@(value)];}
    }
    BOOL valid = complete && sourceIDs.count > 0 &&
        [sourceIDs isEqualToSet:matchedIDs] && matchedPositiveLayers == matchedIDs.count;
    NSArray *sourceList = [sourceIDs.allObjects sortedArrayUsingSelector:@selector(compare:)];
    if (detailsOut) *detailsOut = @{
        @"valid":@(valid), @"complete":@(complete), @"sourceContextIDs":sourceList,
        @"sourceHostCount":@(hosts.count),
        @"matchedContextIDs":[matchedIDs.allObjects sortedArrayUsingSelector:@selector(compare:)],
        @"matchedLayerCount":@(matchedPositiveLayers), @"observedLayerCount":@(inspected),
        @"nativeTargetClass":NSStringFromClass([target class]),
        @"reason":valid ? @"exact-native-source-layer-set" : @"native-source-layer-set-mismatch"
    };
    // This representative only names the generation in legacy diagnostics.
    // The returned native target, not this ID, selects every verified App layer.
    if (valid && representativeContextOut) *representativeContextOut = [sourceList.firstObject unsignedIntValue];
    return valid ? target : nil;
}

// iOS 17.1.1 `_UIScenePresenter` has no `layerTarget`, so a multi-context App
// (WeChat after any text input owns two App contexts) can never pass the native
// whole-App target check above and fullscreen -> Mini always failed. Verify the
// same fact structurally: every App layer host under the exact source presenter
// belongs to the exact Scene's own layer set, and every positive Scene layer is
// hosted. The caller then presents the whole Scene, never a single context (356).
static NSArray<NSNumber *> *MFSceneOwnerHandoffWholeSceneContextIDsV356(
    id presenter, id scene, NSDictionary **detailsOut
) {
    if (detailsOut) *detailsOut = @{@"valid":@NO, @"reason":@"whole-scene-source-unavailable"};
    if (presenter == nil || scene == nil ||
        MFSceneOwnerHandoffObjectGetter(presenter, @"scene", NULL) != scene) return nil;
    id view = MFSceneOwnerHandoffObjectGetter(presenter, @"presentationView", NULL);
    NSArray *hosts = MFSceneOwnerHandoffLayerHostCandidatesV157(view);
    id manager = MFSceneOwnerHandoffObjectGetter(scene, @"layerManager", NULL);
    id layers = MFSceneOwnerHandoffObjectGetter(manager, @"layers", NULL);
    if (hosts.count < 2 || hosts.count >= 12 ||
        ![layers conformsToProtocol:@protocol(NSFastEnumeration)]) return nil;
    NSMutableSet<NSNumber *> *hostIDs = [NSMutableSet set];
    for (id host in hosts) {
        NSDictionary *e = MFSceneOwnerHandoffIntegerGetterEvidenceV152(host, @"contextId");
        uint32_t value = [e[@"value"] unsignedIntValue];
        if (![e[@"available"] boolValue] || ![e[@"types"] isEqual:@"I16@0:8"] || value == 0) return nil;
        [hostIDs addObject:@(value)];
    }
    NSMutableSet<NSNumber *> *sceneIDs = [NSMutableSet set];
    NSUInteger inspected = 0, positiveLayers = 0;
    for (id layer in layers) {
        if (++inspected > 16) return nil;
        NSDictionary *e = MFSceneOwnerHandoffIntegerGetterEvidenceV152(layer, @"contextID");
        if (![e[@"available"] boolValue] || ![e[@"types"] isEqual:@"I16@0:8"]) return nil;
        uint32_t value = [e[@"value"] unsignedIntValue];
        if (value > 0) {positiveLayers++;[sceneIDs addObject:@(value)];}
    }
    BOOL valid = hostIDs.count == hosts.count && positiveLayers == sceneIDs.count &&
        [hostIDs isEqualToSet:sceneIDs];
    NSArray<NSNumber *> *sorted = [hostIDs.allObjects sortedArrayUsingSelector:@selector(compare:)];
    if (detailsOut) *detailsOut = @{
        @"valid":@(valid), @"sourceContextIDs":sorted, @"sourceHostCount":@(hosts.count),
        @"sceneContextIDs":[sceneIDs.allObjects sortedArrayUsingSelector:@selector(compare:)],
        @"reason":valid ? @"whole-scene-context-set" : @"whole-scene-context-set-mismatch"
    };
    return valid ? sorted : nil;
}

static BOOL MFSceneOwnerHandoffEvidenceContainsContextV162(
    NSDictionary<NSString *, id> *presenterEvidence,
    uint32_t contextId,
    BOOL *remoteLayerOut
) {
    NSDictionary<NSString *, id> *viewEvidence =
        [presenterEvidence[@"viewEvidence"]
            isKindOfClass:NSDictionary.class] ?
            presenterEvidence[@"viewEvidence"] : @{};
    if (remoteLayerOut != NULL) {
        *remoteLayerOut =
            [viewEvidence[@"concreteRemoteLayerEvidence"] boolValue];
    }
    NSArray<NSDictionary<NSString *, id> *> *layers =
        [viewEvidence[@"layerContextEvidence"]
            isKindOfClass:NSArray.class] ?
            viewEvidence[@"layerContextEvidence"] : @[];
    for (NSDictionary<NSString *, id> *layer in layers) {
        NSDictionary<NSString *, id> *getters =
            [layer[@"integerGetters"]
                isKindOfClass:NSDictionary.class] ?
                layer[@"integerGetters"] : @{};
        NSDictionary<NSString *, id> *entry =
            [getters[@"contextId"] isKindOfClass:NSDictionary.class] ?
                getters[@"contextId"] : @{};
        if ([entry[@"available"] boolValue] &&
            [entry[@"types"] isEqualToString:@"I16@0:8"] &&
            [entry[@"value"] unsignedIntValue] == contextId) {
            return YES;
        }
    }
    return NO;
}

static NSDictionary<NSString *, id> *
MFSceneOwnerHandoffViewEvidenceV148(id rootView) {
    if (rootView == nil) {
        return @{
            @"available": @NO,
            @"viewCount": @0,
            @"layerCount": @0,
            @"candidateViewClasses": @[],
            @"candidateLayerClasses": @[],
            @"layerContextEvidence": @[],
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
    NSMutableArray<NSDictionary<NSString *, id> *> *layerContextEvidence =
        [NSMutableArray array];
    NSUInteger viewCount = 0;
    NSUInteger layerCount = 0;
    NSUInteger contentsLayerCount = 0;
    NSUInteger excludedKeyboardHostCount = 0;
    NSHashTable *excludedKeyboardLayers = [NSHashTable hashTableWithOptions:
        NSPointerFunctionsObjectPointerPersonality];
    id applicationSceneView = nil;
    id firstCandidateLayer = nil;
    while (pendingViews.count > 0 && viewCount < maximumViews) {
        id view = pendingViews.firstObject;
        [pendingViews removeObjectAtIndex:0];
        viewCount += 1;
        BOOL candidate = MFSceneOwnerHandoffClassNameContains(
            view, viewFragments
        );
        if (candidate && candidateViewClasses.count < 12) {
            [candidateViewClasses addObject:
                MFSceneOwnerHandoffRuntimeClassToken(view)];
        }
        if (MFSceneOwnerHandoffIsKeyboardHostViewV355(view)) {
            // The keyboard host stays visible in candidateViewClasses for
            // diagnostics but never contributes App source contexts.
            id keyboardLayer = MFSceneOwnerHandoffObjectGetter(
                view, @"layer", NULL
            );
            if (keyboardLayer != nil) {
                [excludedKeyboardLayers addObject:keyboardLayer];
            }
            excludedKeyboardHostCount += 1;
            continue;
        }
        NSString *viewClass = MFSceneOwnerHandoffRuntimeClassToken(view);
        if (applicationSceneView == nil &&
            ([viewClass containsString:@"ApplicationSceneView"] ||
             [viewClass containsString:@"DeviceApplicationSceneView"])) {
            applicationSceneView = view;
        }
        id layer = MFSceneOwnerHandoffObjectGetter(
            view, @"layer", NULL
        );
        if (layer != nil) {
            [pendingLayers addObject:layer];
        }
        id subviews = MFSceneOwnerHandoffObjectGetter(
            view, @"subviews", NULL
        );
        if ([subviews isKindOfClass:NSArray.class]) {
            [pendingViews addObjectsFromArray:subviews];
        }
    }
    while (pendingLayers.count > 0 && layerCount < maximumLayers) {
        id layer = pendingLayers.firstObject;
        [pendingLayers removeObjectAtIndex:0];
        if ([excludedKeyboardLayers containsObject:layer]) {
            continue;
        }
        layerCount += 1;
        if (MFSceneOwnerHandoffClassNameContains(layer, layerFragments) &&
            candidateLayerClasses.count < 12) {
            [candidateLayerClasses addObject:
                MFSceneOwnerHandoffRuntimeClassToken(layer)];
            if ([MFSceneOwnerHandoffRuntimeClassToken(layer)
                    containsString:@"LayerHost"] &&
                layerContextEvidence.count < 12) {
                [layerContextEvidence addObject:
                    MFSceneOwnerHandoffLayerContextEvidenceV152(layer)];
            }
            if (firstCandidateLayer == nil) {
                firstCandidateLayer = layer;
            }
        }
        if (MFSceneOwnerHandoffObjectGetter(
                layer, @"contents", NULL) != nil) {
            contentsLayerCount += 1;
        }
        id sublayers = MFSceneOwnerHandoffObjectGetter(
            layer, @"sublayers", NULL
        );
        if ([sublayers isKindOfClass:NSArray.class]) {
            [pendingLayers addObjectsFromArray:sublayers];
        }
    }

    NSString *handleTypes = @"";
    id sceneHandle = MFSceneOwnerHandoffObjectGetter(
        applicationSceneView, @"sceneHandle", &handleTypes
    );
    NSString *applicationHandleTypes = @"";
    id applicationSceneHandle = MFSceneOwnerHandoffObjectGetter(
        applicationSceneView, @"applicationSceneHandle",
        &applicationHandleTypes
    );
    id exactHandle = sceneHandle ?: applicationSceneHandle;
    NSString *sceneIdentifierTypes = @"";
    id sceneIdentifierValue = MFSceneOwnerHandoffObjectGetter(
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
    id rootWindow = MFSceneOwnerHandoffObjectGetter(
        rootView, @"window", NULL
    );
    id applicationWindow = MFSceneOwnerHandoffObjectGetter(
        applicationSceneView, @"window", NULL
    );
    id rootLayer = MFSceneOwnerHandoffObjectGetter(
        rootView, @"layer", NULL
    );
    return @{
        @"available": @YES,
        @"rootViewToken": MFSceneOwnerHandoffRuntimeObjectToken(rootView),
        @"rootViewClass": MFSceneOwnerHandoffRuntimeClassToken(rootView),
        @"rootFrame": MFSceneOwnerHandoffRectGetter(
            rootView, @"frame", &rootFrameTypes),
        @"rootFrameTypes": rootFrameTypes,
        @"rootBounds": MFSceneOwnerHandoffRectGetter(
            rootView, @"bounds", &rootBoundsTypes),
        @"rootBoundsTypes": rootBoundsTypes,
        @"rootTransform": MFSceneOwnerHandoffAffineTransformGetter(
            rootView, @"transform", &rootTransformTypes),
        @"rootTransformTypes": rootTransformTypes,
        @"rootWindowToken": MFSceneOwnerHandoffRuntimeObjectToken(rootWindow),
        @"rootLayerToken": MFSceneOwnerHandoffRuntimeObjectToken(rootLayer),
        @"rootLayerClass": MFSceneOwnerHandoffRuntimeClassToken(rootLayer),
        @"rootLayerFrame": MFSceneOwnerHandoffRectGetter(
            rootLayer, @"frame", NULL),
        @"rootLayerBounds": MFSceneOwnerHandoffRectGetter(
            rootLayer, @"bounds", NULL),
        @"rootLayerAffineTransform":
            MFSceneOwnerHandoffAffineTransformGetter(
                rootLayer, @"affineTransform", &rootLayerTransformTypes),
        @"rootLayerAffineTransformTypes": rootLayerTransformTypes,
        @"viewCount": @(viewCount),
        @"viewTraversalTruncated": @(pendingViews.count > 0),
        @"layerCount": @(layerCount),
        @"layerTraversalTruncated": @(pendingLayers.count > 0),
        @"candidateViewClasses": [candidateViewClasses copy],
        @"candidateLayerClasses": [candidateLayerClasses copy],
        @"layerContextEvidence": [layerContextEvidence copy],
        @"excludedKeyboardHostCount": @(excludedKeyboardHostCount),
        @"candidateLayerCount": @(candidateLayerClasses.count),
        @"contentsLayerCount": @(contentsLayerCount),
        @"concreteRemoteLayerEvidence": @(
            candidateLayerClasses.count > 0 || contentsLayerCount > 0),
        @"applicationSceneViewToken":
            MFSceneOwnerHandoffRuntimeObjectToken(applicationSceneView),
        @"applicationSceneViewClass":
            MFSceneOwnerHandoffRuntimeClassToken(applicationSceneView),
        @"applicationSceneViewFrame":
            MFSceneOwnerHandoffRectGetter(
                applicationSceneView, @"frame", &applicationFrameTypes),
        @"applicationSceneViewFrameTypes": applicationFrameTypes,
        @"applicationSceneViewBounds":
            MFSceneOwnerHandoffRectGetter(
                applicationSceneView, @"bounds", &applicationBoundsTypes),
        @"applicationSceneViewBoundsTypes": applicationBoundsTypes,
        @"applicationSceneViewTransform":
            MFSceneOwnerHandoffAffineTransformGetter(
                applicationSceneView, @"transform",
                &applicationTransformTypes),
        @"applicationSceneViewTransformTypes": applicationTransformTypes,
        @"applicationSceneViewWindowToken":
            MFSceneOwnerHandoffRuntimeObjectToken(applicationWindow),
        @"sceneHandleToken": MFSceneOwnerHandoffRuntimeObjectToken(exactHandle),
        @"sceneHandleClass": MFSceneOwnerHandoffRuntimeClassToken(exactHandle),
        @"sceneHandleGetterTypes": handleTypes,
        @"applicationSceneHandleGetterTypes": applicationHandleTypes,
        @"sceneIdentifier":
            [sceneIdentifierValue isKindOfClass:NSString.class] ?
                sceneIdentifierValue : @"",
        @"sceneIdentifierGetterTypes": sceneIdentifierTypes,
        @"firstCandidateLayerToken":
            MFSceneOwnerHandoffRuntimeObjectToken(firstCandidateLayer),
        @"firstCandidateLayerClass":
            MFSceneOwnerHandoffRuntimeClassToken(firstCandidateLayer),
        @"firstCandidateLayerFrame": MFSceneOwnerHandoffRectGetter(
            firstCandidateLayer, @"frame", NULL),
        @"firstCandidateLayerBounds": MFSceneOwnerHandoffRectGetter(
            firstCandidateLayer, @"bounds", NULL),
        @"firstCandidateLayerAffineTransform":
            MFSceneOwnerHandoffAffineTransformGetter(
                firstCandidateLayer, @"affineTransform",
                &candidateLayerTransformTypes),
        @"firstCandidateLayerAffineTransformTypes":
            candidateLayerTransformTypes
    };
}

static NSDictionary<NSString *, id> *
MFSceneOwnerHandoffPresenterEvidenceV148(id presenter) {
    if (presenter == nil) {
        return @{
            @"alive": @NO,
            @"presenterToken": @"",
            @"presenterClass": @"",
            @"identifier": @"",
            @"presentationViewAvailable": @NO,
            @"relevantApplicationPresenter": @NO,
            @"viewEvidence":
                MFSceneOwnerHandoffViewEvidenceV148(nil)
        };
    }
    NSString *identifierTypes = @"";
    id identifierValue = MFSceneOwnerHandoffObjectGetter(
        presenter, @"identifier", &identifierTypes
    );
    NSString *identifier = [identifierValue isKindOfClass:NSString.class] ?
        identifierValue : @"";
    NSString *sceneTypes = @"";
    id scene = MFSceneOwnerHandoffObjectGetter(
        presenter, @"scene", &sceneTypes
    );
    BOOL relevant = [identifier containsString:
        @"SBDeviceApplicationSceneViewController"] ||
        [identifier hasPrefix:@"sceneID:"] ||
        [identifier hasPrefix:@"meiflow-pre-release-layer-"];
    NSString *presentationViewTypes = @"";
    id presentationView = relevant ? MFSceneOwnerHandoffObjectGetter(
        presenter, @"presentationView", &presentationViewTypes
    ) : nil;
    NSDictionary<NSString *, id> *viewEvidence =
        MFSceneOwnerHandoffViewEvidenceV148(presentationView);
    Class presenterClass = [presenter class];
    return @{
        @"alive": @YES,
        @"presenterToken": MFSceneOwnerHandoffRuntimeObjectToken(presenter),
        @"presenterClass": MFSceneOwnerHandoffRuntimeClassToken(presenter),
        @"identifier": identifier,
        @"identifierGetterTypes": identifierTypes,
        @"sceneToken": MFSceneOwnerHandoffRuntimeObjectToken(scene),
        @"sceneClass": MFSceneOwnerHandoffRuntimeClassToken(scene),
        @"sceneGetterTypes": sceneTypes,
        @"presentationViewAvailable": @(presentationView != nil),
        @"presentationViewGetterTypes": presentationViewTypes,
        @"viewTraversalSkippedByIdentifier": @(!relevant),
        @"modifyPresentationContextTypes":
            MFSceneOwnerHandoffRuntimeMethodTypes(class_getInstanceMethod(
                presenterClass,
                NSSelectorFromString(@"modifyPresentationContext:"))),
        @"activateTypes": MFSceneOwnerHandoffRuntimeMethodTypes(
            class_getInstanceMethod(
                presenterClass, NSSelectorFromString(@"activate"))),
        @"deactivateTypes": MFSceneOwnerHandoffRuntimeMethodTypes(
            class_getInstanceMethod(
                presenterClass, NSSelectorFromString(@"deactivate"))),
        @"invalidateTypes": MFSceneOwnerHandoffRuntimeMethodTypes(
            class_getInstanceMethod(
                presenterClass, NSSelectorFromString(@"invalidate"))),
        @"relevantApplicationPresenter": @(relevant),
        @"viewEvidence": viewEvidence
    };
}

@interface MFSceneOwnerHandoffController ()

@property (nonatomic, copy, nullable)
    MFSceneOwnerHandoffObservationBlock storedObserverBlock;
@property (nonatomic, assign) BOOL hookInstalled;
@property (nonatomic, assign) NSUInteger installAttemptCount;
@property (nonatomic, copy) NSString *observedMethodTypes;
@property (nonatomic, copy)
    NSDictionary<NSString *, NSNumber *> *contractDetails;
@property (nonatomic, strong)
    NSMutableArray<MFSceneOwnerHandoffHookTarget *> *hookTargets;
@property (nonatomic, strong)
    NSMapTable<id, MFSceneOwnerHandoffShadowState *> *shadowStates;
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
@property (nonatomic, assign) BOOL preparationWorker;
@property (nonatomic, weak) MFSceneOwnerHandoffController *preparationObserver;
@property (nonatomic, strong) id preparationScene;
@property (nonatomic, strong) NSMutableDictionary<NSString *, MFSceneOwnerHandoffController *> *preparationWorkers;
@property (nonatomic, strong) NSMapTable *knownHandoffsByScene;
@property (nonatomic, strong, nullable) NSDictionary *authorizedSourceRefreshObservation;
@property (nonatomic, strong, nullable) id retainedLayerTargetV153;
@property (nonatomic, assign) uint32_t retainedLayerTargetContextIdV153;
@property (nonatomic, copy) NSString *retainedLayerTargetSceneTokenV153;
@property (nonatomic, copy) NSString *retainedLayerTargetPresenterTokenV153;
@property (nonatomic, copy, nullable) NSString *seedRejectedSceneTokenV355;
@property (nonatomic, assign) NSUInteger retainedLayerTargetGenerationV153;
@property (nonatomic, assign) NSUInteger layerTargetFactoryInvocationCountV153;
@property (nonatomic, assign) NSUInteger layerTargetFactorySuccessCountV153;
@property (nonatomic, assign) NSUInteger layerTargetReleaseCountV153;
@property (nonatomic, strong, nullable) id retainedLayerPresenterV154;
@property (nonatomic, copy) NSString *retainedLayerPresenterIdentifierV154;
@property (nonatomic, assign) uint32_t retainedLayerPresenterContextIdV154;
@property (nonatomic, assign) NSUInteger retainedLayerPresenterGenerationV154;
@property (nonatomic, strong, nullable)
    NSDate *retainedLayerPresenterCreatedAtV154;
@property (nonatomic, assign) NSUInteger pendingLayerPresenterGenerationV154;
@property (nonatomic, assign) NSUInteger layerPresenterCreateCountV154;
@property (nonatomic, assign) NSUInteger layerPresenterCreateSuccessCountV154;
@property (nonatomic, assign) NSUInteger layerPresenterInvalidateCountV154;
@property (nonatomic, assign) NSUInteger layerPresenterInvalidateFailureCountV154;
@property (nonatomic, assign) BOOL targetLayerMatchObserverInstalledV157;
@property (nonatomic, assign)
    NSUInteger targetLayerMatchScheduledGenerationV157;
@property (nonatomic, copy)
    NSString *targetLayerMatchTransitionIdentifierV157;
@property (nonatomic, assign) NSUInteger targetLayerMatchSampleCountV157;
@property (nonatomic, assign)
    NSUInteger targetLayerMatchCandidateCountV157;
@property (nonatomic, assign)
    NSUInteger targetLayerMatchInvocationCountV157;
@property (nonatomic, assign) NSUInteger targetLayerMatchTrueCountV157;
@property (nonatomic, assign)
    NSUInteger targetLayerMatchExceptionCountV157;
@property (nonatomic, assign)
    NSUInteger activeOwnerAttemptedGenerationV162;
@property (nonatomic, assign)
    NSUInteger activeOwnerPendingGenerationV162;
@property (nonatomic, assign) BOOL activeOwnerActivateInvokedV162;
@property (nonatomic, assign) BOOL activeOwnerActivateSucceededV162;
@property (nonatomic, assign) BOOL activeOwnerCurrentV162;
@property (nonatomic, assign) BOOL activeOwnerCleanupStartedV162;
@property (nonatomic, weak, nullable) id activeOwnerSourceOwnerV162;
@property (nonatomic, copy) NSString *activeOwnerSourceOwnerTokenV162;
@property (nonatomic, assign) BOOL activeOwnerSourceReleasedV162;
@property (nonatomic, copy) NSString *activeOwnerTokenV162;
@property (nonatomic, copy) NSString *activeOwnerTransitionIdentifierV162;
@property (nonatomic, copy) NSString *activeSceneProtectionLeaseTokenV162;
@property (nonatomic, assign) BOOL activeSceneProtectionActiveV162;
@property (nonatomic, strong, nullable) MFSceneSurfaceHandoff
    *activeSceneSurfaceHandoffV163;
@property (nonatomic, assign)
    NSUInteger activeOwnerActivateInvocationCountV162;
@property (nonatomic, assign)
    NSUInteger activeOwnerActivateSuccessCountV162;
@property (nonatomic, assign) NSUInteger activeOwnerAssignmentCountV162;
@property (nonatomic, assign) NSUInteger activeOwnerSourceReleaseCountV162;
@property (nonatomic, assign) NSUInteger activeOwnerCleanupCountV162;
@property (nonatomic, assign) NSUInteger activeSceneProtectionBeginCountV162;
@property (nonatomic, assign) NSUInteger activeSceneProtectionEndCountV162;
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
            (MFSceneOwnerHandoffWeakBox *)previousPresenterWeakBox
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
- (MFSceneOwnerHandoffController *)preparationWorkerForScene:(id)scene create:(BOOL)create;
- (void)pruneIdlePreparationWorkers;
- (void)consumePreparationObservation:(NSDictionary *)observation;
- (BOOL)hasClaimedActiveSceneSurfaceHandoffV164ForScene:(nullable id)scene;
- (void)maybeCreateRetainedLayerTargetV153ForObservation:
    (NSDictionary<NSString *, id> *)observation;
- (void)maybeCreateInactiveLayerPresenterV154ForObservation:
    (NSDictionary<NSString *, id> *)observation;
- (void)logRetainedLayerTargetV153WithPhase:(NSString *)phase
                                  transition:(NSString *)transition
                                    sequence:(NSUInteger)sequence
                                 preEvidence:
    (NSDictionary<NSString *, id> *)preEvidence
                                postEvidence:
    (NSDictionary<NSString *, id> *)postEvidence;
- (void)logRetainedLayerPresenterV154WithPhase:(NSString *)phase
                                    transition:(NSString *)transition
                                      sequence:(NSUInteger)sequence;
- (void)handleMainTransitionPrepareV162:(NSNotification *)notification;
- (void)recordSceneLayerTargetMatchV157ForPresenter:(id)presenter
                                         phase:(NSString *)phase
                                  transitionID:(NSString *)transitionID
                                    generation:(NSUInteger)generation
                                     contextId:(uint32_t)contextId
                                    ownerToken:(NSString *)ownerToken;
- (void)capturePreSetterSceneLayerMatchV157ForPresenter:(id)presenter
                                              ownerToken:(NSString *)ownerToken;
- (BOOL)resolveSourceOwnerV157:(id _Nullable * _Nullable)ownerOut
                      presenter:(id _Nullable * _Nullable)presenterOut
                       sequence:(NSUInteger * _Nullable)sequenceOut;
- (void)attemptActiveOwnerHandoffV162ForTransitionID:(NSString *)transitionID
                                          generation:(NSUInteger)generation
                                           contextId:(uint32_t)contextId;
- (void)observeActiveOwnerSetterV162:
    (NSDictionary<NSString *, id> *)observation;
- (void)sampleActiveOwnerV162WithPhase:(NSString *)phase
                             generation:(NSUInteger)generation
                              contextId:(uint32_t)contextId;
- (void)cleanupActiveOwnerV162ForGeneration:(NSUInteger)generation
                                      reason:(NSString *)reason;
- (MFSceneOwnerHandoffWeakBox *)weakShadowPresenterBoxForOwner:(id)owner;
- (void)scheduleHandoffFollowupsForWeakBox:
            (MFSceneOwnerHandoffWeakBox *)weakBox
                                      ownerToken:(NSString *)ownerToken
                                        sequence:(NSUInteger)sequence
                                       identifier:(NSString *)identifier;

@end

static void MFSceneOwnerHandoffInvokeHook(
        id owner,
        SEL selector,
        id newPresenter,
        MFSceneOwnerHandoffSetterImplementation originalSetter,
        Class hookTargetClass,
        IMP hookImplementation,
        NSString *hookTargetClassName,
        NSString *hookTargetRelationship) {
    BOOL setterRanOnMainThread = NSThread.isMainThread;
    MFSceneOwnerHandoffController *observer =
        MFSceneOwnerHandoffControllerInstance;
    if (originalSetter == NULL) {
        return;
    }

    BOOL outermostInvocation = MFSceneOwnerHandoffHookDepth == 0;
    Class outermostTargetClass =
        (__bridge Class)MFSceneOwnerHandoffOutermostTargetClass;
    BOOL nestedSuperclassInvocation = !outermostInvocation &&
        MFSceneOwnerHandoffOutermostOwnerToken ==
            (__bridge void *)owner &&
        MFSceneOwnerHandoffOutermostPresenterToken ==
            (__bridge void *)newPresenter &&
        outermostTargetClass != Nil && hookTargetClass != Nil &&
        outermostTargetClass != hookTargetClass &&
        MFSceneOwnerHandoffRuntimeClassIsSubclassOfClass(
            outermostTargetClass, hookTargetClass);
    BOOL unsafeNestedInvocation = !outermostInvocation &&
        !nestedSuperclassInvocation;
    if (outermostInvocation) {
        MFSceneOwnerHandoffOutermostOwnerToken = (__bridge void *)owner;
        MFSceneOwnerHandoffOutermostPresenterToken =
            (__bridge void *)newPresenter;
        MFSceneOwnerHandoffOutermostTargetClass =
            (__bridge void *)hookTargetClass;
        MFSceneOwnerHandoffOutermostContinuityUnsafe = NO;
    } else if (unsafeNestedInvocation) {
        MFSceneOwnerHandoffOutermostContinuityUnsafe = YES;
    }
    MFSceneOwnerHandoffHookDepth += 1;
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

        MFSceneOwnerHandoffWeakBox *previousPresenterWeakBox =
            [observer weakShadowPresenterBoxForOwner:owner];
        NSDictionary<NSString *, id> *prePreviousPresenterEvidence =
            MFSceneOwnerHandoffPresenterEvidenceV148(
                previousPresenterWeakBox.object
            );
        if (newPresenter == nil) {
            [observer capturePreSetterSceneLayerMatchV157ForPresenter:
                previousPresenterWeakBox.object
                                                   ownerToken:
                MFSceneOwnerHandoffRuntimeObjectToken(owner)];
        }
        originalSetter(owner, selector, newPresenter);

        @try {
            NSDictionary<NSString *, id> *shadow =
                [observer advanceShadowForOwner:owner
                                    newPresenter:newPresenter
                         setterRanOnMainThread:setterRanOnMainThread
                               continuitySafe:
                    !MFSceneOwnerHandoffOutermostContinuityUnsafe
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
        MFSceneOwnerHandoffHookDepth -= 1;
        if (MFSceneOwnerHandoffHookDepth == 0) {
            MFSceneOwnerHandoffOutermostOwnerToken = NULL;
            MFSceneOwnerHandoffOutermostPresenterToken = NULL;
            MFSceneOwnerHandoffOutermostTargetClass = NULL;
            MFSceneOwnerHandoffOutermostContinuityUnsafe = NO;
        }
    }
}

@implementation MFSceneOwnerHandoffController

+ (instancetype)sharedController {
    static MFSceneOwnerHandoffController *observer = nil;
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
        observer.retainedLayerTargetSceneTokenV153 = @"";
        observer.retainedLayerTargetPresenterTokenV153 = @"";
        observer.retainedLayerPresenterIdentifierV154 = @"";
        observer.targetLayerMatchTransitionIdentifierV157 = @"";
        observer.activeOwnerSourceOwnerTokenV162 = @"";
        observer.activeOwnerTokenV162 = @"";
        observer.activeOwnerTransitionIdentifierV162 = @"";
        observer.activeSceneProtectionLeaseTokenV162 = @"";
        MFSceneOwnerHandoffControllerInstance = observer;
    });
    return observer;
}

- (MFSceneOwnerHandoffObservationBlock)observerBlock {
    @synchronized (self) {
        return [self.storedObserverBlock copy];
    }
}

- (void)setObserverBlock:(MFSceneOwnerHandoffObservationBlock)observerBlock {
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
        MFSceneOwnerHandoffControllerInstance = self;
        Class ownerClass = NSClassFromString(
            MFSceneOwnerHandoffClassName);
        SEL setterSelector = NSSelectorFromString(
            MFSceneOwnerHandoffSetterName);
        SEL getterSelector = NSSelectorFromString(
            MFSceneOwnerHandoffActiveGetterName);
        Method method = ownerClass == Nil ? NULL :
            class_getInstanceMethod(ownerClass, setterSelector);
        self.observedMethodTypes =
            MFSceneOwnerHandoffRuntimeMethodTypes(method);
        self.contractDetails =
            MFSceneOwnerHandoffSetterContractDetails(method);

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
                MFSceneOwnerHandoffRuntimeDirectInstanceMethod(
                    candidate, setterSelector);
            if (directSetter == NULL) {
                continue;
            }
            self.directSetterImplementationCount += 1;

            Method effectiveGetter = class_getInstanceMethod(
                candidate, getterSelector);
            Method directGetter =
                MFSceneOwnerHandoffRuntimeDirectInstanceMethod(
                    candidate, getterSelector);
            BOOL setterContractValid =
                MFSceneOwnerHandoffSetterContract(directSetter);
            BOOL getterContractValid =
                MFSceneOwnerHandoffActiveGetterContract(effectiveGetter);
            if (setterContractValid) {
                self.exactSetterContractCount += 1;
            }
            NSString *relationship =
                MFSceneOwnerHandoffRuntimeClassRelationship(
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
                        MFSceneOwnerHandoffRuntimeMethodTypes(directSetter),
                    @"setterContractValid": @(setterContractValid),
                    @"activeGetterImplementation":
                        MFSceneOwnerHandoffRuntimeImplementationSource(
                            directGetter, effectiveGetter),
                    @"activeGetterTypes":
                        MFSceneOwnerHandoffRuntimeMethodTypes(effectiveGetter),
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
                    MFSceneOwnerHandoffHookTarget *target =
                        [MFSceneOwnerHandoffHookTarget new];
                    target.targetClass = candidate;
                    target.className = className;
                    target.relationship = relationship;
                    target.originalSetter =
                        (MFSceneOwnerHandoffSetterImplementation)
                            directOriginal;
                    MFSceneOwnerHandoffHookTarget *hookTarget = target;
                    IMP hookImplementation = imp_implementationWithBlock(
                        ^(id owner, id newPresenter) {
                            MFSceneOwnerHandoffSetterImplementation
                                originalSetter = hookTarget.originalSetter;
                            MFSceneOwnerHandoffInvokeHook(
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
                            (MFSceneOwnerHandoffSetterImplementation)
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
                    MFSceneOwnerHandoffTargetDiagnosticsLimit) {
                [diagnostics addObject:[entry copy]];
            } else {
                self.targetDiagnosticsDroppedCount += 1;
            }
        }
        self.hookTargetDiagnostics = [diagnostics copy];
        self.hookInstalled = self.hookedTargetCount > 0;
        if (self.hookInstalled &&
            !self.targetLayerMatchObserverInstalledV157) {
            [NSNotificationCenter.defaultCenter
                addObserver:self
                   selector:@selector(handleMainTransitionPrepareV162:)
                       name:
                MFSystemMainTransitionPrepareDidObserveNotification
                     object:nil];
            self.targetLayerMatchObserverInstalledV157 = YES;
        }
    }
}

- (MFSceneOwnerHandoffWeakBox *)weakShadowPresenterBoxForOwner:(id)owner {
    MFSceneOwnerHandoffWeakBox *box =
        [MFSceneOwnerHandoffWeakBox new];
    if (owner == nil) {
        return box;
    }
    @synchronized (self) {
        MFSceneOwnerHandoffShadowState *state =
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
            (MFSceneOwnerHandoffWeakBox *)previousPresenterWeakBox
 setterRanOnMainThread:(BOOL)setterRanOnMainThread
    hookTargetClassName:(NSString *)hookTargetClassName
   hookTargetRelationship:(NSString *)hookTargetRelationship
            selector:(SEL)selector {
    // The hook reaches this method only after the original setter returned;
    // take the timestamp before any optional diagnostic getter is evaluated.
    NSDate *capturedAt = [NSDate date];
    NSString *identifierGetterTypes = @"";
    id identifierValue = MFSceneOwnerHandoffObjectGetter(
        newPresenter, @"identifier", &identifierGetterTypes);
    NSString *newPresenterIdentifier =
        [identifierValue isKindOfClass:NSString.class] ?
            identifierValue : @"";
    NSDictionary<NSString *, id> *prePreviousEvidence =
        [prePreviousPresenterEvidence isKindOfClass:NSDictionary.class] ?
            prePreviousPresenterEvidence :
            MFSceneOwnerHandoffPresenterEvidenceV148(nil);
    NSDictionary<NSString *, id> *postPreviousEvidence =
        MFSceneOwnerHandoffPresenterEvidenceV148(
            previousPresenterWeakBox.object
        );
    NSDictionary<NSString *, id> *newPresenterEvidence =
        MFSceneOwnerHandoffPresenterEvidenceV148(newPresenter);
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
        NSSelectorFromString(MFSceneOwnerHandoffActiveGetterName));
    NSString *runtimeActiveGetterTypes =
        MFSceneOwnerHandoffRuntimeMethodTypes(runtimeActiveGetter);
    BOOL runtimeActiveGetterContractValid =
        MFSceneOwnerHandoffActiveGetterContract(runtimeActiveGetter);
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
            MFSceneOwnerHandoffRuntimeClassNameToken(owner),
        @"observationMode": observationMode,
        @"authoritativeForTakeover": @(shadowAuthorityCandidate),
        @"mutationEligible": @(shadowAuthorityCandidate),
        @"ownerObject": owner ?: NSNull.null,
        @"ownerToken": MFSceneOwnerHandoffRuntimeObjectToken(owner),
        @"ownerClass": MFSceneOwnerHandoffRuntimeClassToken(owner),
        @"newPresenterToken":
            MFSceneOwnerHandoffRuntimeObjectToken(newPresenter),
        @"newPresenterClass":
            MFSceneOwnerHandoffRuntimeClassToken(newPresenter),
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
            MFSceneOwnerHandoffRuntimeObjectToken(shadowPreviousPresenter),
        @"shadowPreviousPresenterClass":
            MFSceneOwnerHandoffRuntimeClassToken(shadowPreviousPresenter),
        @"shadowNewPresenterObject": newPresenter ?: NSNull.null,
        @"shadowNewPresenterToken":
            MFSceneOwnerHandoffRuntimeObjectToken(newPresenter),
        @"shadowNewPresenterClass":
            MFSceneOwnerHandoffRuntimeClassToken(newPresenter),
        @"shadowPreviousPresenterSceneObject":
            previousScene ?: NSNull.null,
        @"shadowPreviousPresenterSceneToken":
            MFSceneOwnerHandoffRuntimeObjectToken(previousScene),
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
        @"shadowOwnerEpochToken": MFSceneOwnerHandoffRuntimeObjectToken(epoch),
        @"shadowCapabilityObject": capability ?: NSNull.null,
        @"shadowCapabilityToken":
            MFSceneOwnerHandoffRuntimeObjectToken(capability),
        @"shadowCapabilitySequence": shadowAuthorityCandidate ?
            (shadow[@"sequence"] ?: @0) : @0,
        @"shadowHookTargetClassObject":
            hookTargetClass == Nil ? NSNull.null : (id)hookTargetClass,
        @"shadowHookTargetClassName":
            hookTargetClass == Nil ? @"" : NSStringFromClass(hookTargetClass),
        @"shadowHookImplementationToken":
            shadow[@"hookImplementationToken"] ?: @"",
        @"prioritizedGetterName":
            MFSceneOwnerHandoffActiveGetterName,
        @"prioritizedGetterTypes": runtimeActiveGetterTypes ?: @"",
        @"runtimeActiveGetterContractValid":
            @(runtimeActiveGetterContractValid),
        @"prioritizedGetterAvailable": @NO,
        @"oldPresenterGetterSucceeded": @NO,
        @"currentPresenterGetterSucceeded": @NO,
        @"postCurrentMatchesArgument": @NO,
        @"setterRanOnMainThread": @(setterRanOnMainThread),
        @"sceneObject": scene ?: NSNull.null,
        @"sceneToken": MFSceneOwnerHandoffRuntimeObjectToken(scene),
        @"sceneClass": MFSceneOwnerHandoffRuntimeClassToken(scene),
        @"sceneGetterTypes": sceneGetterTypes ?: @"",
        @"ownerSceneObject": ownerScene ?: NSNull.null,
        @"ownerSceneToken": MFSceneOwnerHandoffRuntimeObjectToken(ownerScene),
        @"ownerSceneClass": MFSceneOwnerHandoffRuntimeClassToken(ownerScene),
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
        MFSceneOwnerHandoffController *strongSelf = weakSelf;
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
            MFSceneOwnerHandoffRuntimeObjectToken(owner)
                                        sequence:
            [shadow[@"sequence"] unsignedIntegerValue]
                                       identifier:
            prePreviousEvidence[@"identifier"] ?: @""];
    }
}

- (void)scheduleHandoffFollowupsForWeakBox:
            (MFSceneOwnerHandoffWeakBox *)weakBox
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
                MFSceneOwnerHandoffPresenterEvidenceV148(
                    weakBox.object
                );
            NSDictionary<NSString *, id> *viewEvidence =
                [evidence[@"viewEvidence"]
                    isKindOfClass:NSDictionary.class] ?
                    evidence[@"viewEvidence"] : @{};
            MFVerboseLog(@"[MeiFlow] small-window evidence stage=presenter-handoff-followup-v148 owner=%@ sequence=%lu delay=%.2f presenterAlive=%d presenter=%@ identifier=%@ presentationViewAvailable=%d presentationView=%@ viewBounds=%@ applicationSceneView=%@ applicationBounds=%@ applicationWindow=%@ sceneHandle=%@ sceneIdentifier=%@ candidateLayers=%@ layerContexts=%@ contentsLayers=%@ concreteRemoteLayer=%d observerOnly=1 ownerStateMutated=0",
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
                  viewEvidence[@"layerContextEvidence"] ?: @[],
                  viewEvidence[@"contentsLayerCount"] ?: @0,
                  [viewEvidence[@"concreteRemoteLayerEvidence"]
                      boolValue]);
            [self logRetainedLayerTargetV153WithPhase:
                [NSString stringWithFormat:@"followup-%.2f", delay]
                                               transition:@"release-to-nil"
                                                 sequence:sequence
                                              preEvidence:evidence
                                             postEvidence:@{}];
            [self logRetainedLayerPresenterV154WithPhase:
                [NSString stringWithFormat:@"followup-%.2f", delay]
                                                 transition:@"release-to-nil"
                                                   sequence:sequence];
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

    MFSceneOwnerHandoffShadowState *state = nil;
    id previousPresenter = nil;
    BOOL knownBefore = NO;
    BOOL continuityValidBefore = NO;
    NSUInteger sequence = 0;
    @synchronized (self) {
        state = [self.shadowStates objectForKey:owner];
        if (state == nil) {
            state = [MFSceneOwnerHandoffShadowState new];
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
    id newScene = MFSceneOwnerHandoffObjectGetter(
        newPresenter, @"scene", &newSceneGetterTypes);
    NSString *ownerSceneGetterTypes = @"";
    id ownerScene = MFSceneOwnerHandoffObjectGetter(
        owner, @"scene", &ownerSceneGetterTypes);
    NSString *previousSceneGetterTypes = @"";
    id previousScene = MFSceneOwnerHandoffObjectGetter(
        previousPresenter, @"scene", &previousSceneGetterTypes);

    Method targetDirectMethod =
        MFSceneOwnerHandoffRuntimeDirectInstanceMethod(hookTargetClass, selector);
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
        !MFSceneOwnerHandoffOutermostContinuityUnsafe;
    BOOL transitionInputValid = setterRanOnMainThread &&
        invocationContinuitySafe &&
        targetIntegrityValid && currentScenesExact;

    BOOL authorityCandidate = NO;
    id capability = nil;
    id epoch = nil;
    @synchronized (self) {
        MFSceneOwnerHandoffShadowState *currentState =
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
        MFSceneOwnerHandoffShadowState *state =
            [self.shadowStates objectForKey:owner];
        if (state == nil) {
            state = [MFSceneOwnerHandoffShadowState new];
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
            MFSceneOwnerHandoffRuntimeObjectToken(owner)] ||
        ![observation[@"shadowPreviousPresenterToken"] isEqualToString:
            MFSceneOwnerHandoffRuntimeObjectToken(previousPresenter)] ||
        ![observation[@"shadowNewPresenterToken"] isEqualToString:
            MFSceneOwnerHandoffRuntimeObjectToken(newPresenter)] ||
        ![observation[@"shadowCapabilityToken"] isEqualToString:
            MFSceneOwnerHandoffRuntimeObjectToken(capability)] ||
        ![observation[@"shadowOwnerEpochToken"] isEqualToString:
            MFSceneOwnerHandoffRuntimeObjectToken(epoch)] ||
        ![observation[@"actualReceiverRuntimeClass"] isEqualToString:
            MFSceneOwnerHandoffRuntimeClassNameToken(owner)] ||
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
    SEL selector = NSSelectorFromString(MFSceneOwnerHandoffSetterName);
    BOOL consumed = NO;
    @synchronized (self) {
        MFSceneOwnerHandoffShadowState *state =
            [self.shadowStates objectForKey:owner];
        Method directMethod =
            MFSceneOwnerHandoffRuntimeDirectInstanceMethod(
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

- (MFSceneOwnerHandoffController *)preparationWorkerForScene:(id)scene create:(BOOL)create {
    NSAssert(NSThread.isMainThread, @"Scene preparations are main-thread serialized.");
    if (scene == nil) return nil;
    if (self.preparationWorker) {
        return self.preparationScene == scene ? self :
            [self.preparationObserver preparationWorkerForScene:scene create:create];
    }
    if (self.preparationWorkers == nil) self.preparationWorkers = [NSMutableDictionary dictionary];
    if (self.knownHandoffsByScene == nil) self.knownHandoffsByScene = [NSMapTable weakToWeakObjectsMapTable];
    NSString *key = MFSceneOwnerHandoffRuntimeObjectToken(scene);
    MFSceneOwnerHandoffController *worker = self.preparationWorkers[key];
    if (worker == nil && create) {
        worker = [MFSceneOwnerHandoffController new];
        worker.preparationWorker = YES;
        worker.preparationObserver = self;
        worker.preparationScene = scene;
        worker.shadowStates = self.shadowStates;
        self.preparationWorkers[key] = worker;
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(35.0 * NSEC_PER_SEC)),
            dispatch_get_main_queue(), ^{ [weakSelf pruneIdlePreparationWorkers]; });
    }
    return worker;
}

- (void)pruneIdlePreparationWorkers {
    if (self.preparationWorker) {
        [self.preparationObserver pruneIdlePreparationWorkers];
        return;
    }
    for (NSString *key in self.preparationWorkers.allKeys) {
        MFSceneOwnerHandoffController *worker = self.preparationWorkers[key];
        BOOL idle = worker.retainedLayerTargetV153 == nil && worker.retainedLayerPresenterV154 == nil &&
            worker.activeSceneSurfaceHandoffV163 == nil && worker.pendingLayerPresenterGenerationV154 == 0;
#if !defined(MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY)
        idle = idle && ![[MFSceneSurfaceHandoffRegistry sharedRegistry] hasPendingClaimForScene:worker.preparationScene];
#endif
        if (idle) [self.preparationWorkers removeObjectForKey:key];
    }
}

- (BOOL)hasClaimedActiveSceneSurfaceHandoffV164ForScene:(id)scene {
#if !defined(MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY)
    if (scene == nil) {
        return NO;
    }
    MFSceneSurfaceHandoff *handoff = nil;
    MFSceneOwnerHandoffController *observer = self.preparationObserver ?: self;
    @synchronized (self) {
        handoff = [observer.knownHandoffsByScene objectForKey:scene] ?: self.activeSceneSurfaceHandoffV163;
    }
    return handoff != nil &&
        handoff.claimed &&
        !handoff.closed &&
        handoff.presentationLease.scene == scene;
#else
    return NO;
#endif
}

- (void)forgetClosedHandoff:(MFSceneSurfaceHandoff *)handoff {
#if !defined(MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY)
    NSAssert(NSThread.isMainThread, @"Handoff release is main-thread serialized.");
    if (!self.preparationWorker) {
        for (MFSceneOwnerHandoffController *worker in self.preparationWorkers.allValues) {
            if (worker.activeSceneSurfaceHandoffV163 == handoff) [worker forgetClosedHandoff:handoff];
        }
        for (id scene in self.knownHandoffsByScene.keyEnumerator.allObjects) {
            if ([self.knownHandoffsByScene objectForKey:scene] == handoff && handoff.closed &&
                !handoff.executionLease.active && !handoff.presentationLease.active) {
                [self.knownHandoffsByScene removeObjectForKey:scene];
            }
        }
        [self pruneIdlePreparationWorkers];
        return;
    }
    if (handoff == nil || handoff != self.activeSceneSurfaceHandoffV163 ||
        !handoff.claimed || !handoff.closed || handoff.executionLease.active ||
        handoff.presentationLease.active) return;
    [self cleanupActiveOwnerV162ForGeneration:self.retainedLayerPresenterGenerationV154
                                     reason:@"claimed-session-leases-released"];
#else
    (void)handoff;
#endif
}

- (id)nativeSourceViewForExactScene:(id)scene {
    if (!NSThread.isMainThread || scene == nil) return nil;
    if (!self.preparationWorker) return [[self preparationWorkerForScene:scene create:YES] nativeSourceViewForExactScene:scene];
    [self refreshSourceForExactScene:scene];
    id owner=nil, presenter=nil; NSUInteger sequence=0;
    if (![self resolveSourceOwnerV157:&owner presenter:&presenter sequence:&sequence] ||
        MFSceneOwnerHandoffObjectGetter(presenter, @"scene", NULL) != scene) return nil;
    return MFSceneOwnerHandoffObjectGetter(presenter, @"presentationView", NULL);
}

- (UIView *)systemPresentationViewForBundleIdentifier:(NSString *)bundleIdentifier
                                                 scene:(id *)sceneOut {
    if (sceneOut != NULL) *sceneOut = nil;
    if (!NSThread.isMainThread || bundleIdentifier.length == 0) return nil;
    MFSceneOwnerHandoffController *observer=self.preparationObserver ?: self;
    NSString *scenePrefix=[NSString stringWithFormat:@"sceneID:%@-",bundleIdentifier];
    id match=nil, matchScene=nil;
    @synchronized (observer) {
        for (id owner in observer.shadowStates.keyEnumerator) {
            MFSceneOwnerHandoffShadowState *state=[observer.shadowStates objectForKey:owner];
            id presenter=state.lastPresenter;
            if (!state.known || !state.continuityValid || presenter==nil) continue;
            id identifier=MFSceneOwnerHandoffObjectGetter(presenter,@"identifier",NULL);
            if (![identifier isKindOfClass:NSString.class] ||
                ![identifier hasPrefix:@"SBDeviceApplicationSceneViewController:"]) continue;
            id scene=MFSceneOwnerHandoffObjectGetter(presenter,@"scene",NULL);
            id sceneIdentifier=MFSceneOwnerHandoffObjectGetter(scene,@"identifier",NULL);
            if (![sceneIdentifier isKindOfClass:NSString.class] || ![sceneIdentifier hasPrefix:scenePrefix]) continue;
            id view=MFSceneOwnerHandoffObjectGetter(presenter,@"presentationView",NULL);
            Class viewClass=NSClassFromString(@"UIView");
            if (viewClass==Nil || ![view isKindOfClass:viewClass] ||
                MFSceneOwnerHandoffObjectGetter(view,@"window",NULL)==nil) continue;
            // Two visible presenters for one App are ambiguous; take neither.
            if (match!=nil && match!=view) return nil;
            match=view;
            matchScene=scene;
        }
    }
    if (sceneOut != NULL) *sceneOut = matchScene;
    return match;
}

- (id)currentNativePresenterForExactScene:(id)scene excludingPresenter:(id)sourcePresenter {
    if (!NSThread.isMainThread || scene==nil) return nil;
    MFSceneOwnerHandoffController *observer=self.preparationObserver ?: self;
    id match=nil;
    for (id owner in observer.shadowStates.keyEnumerator) {
        MFSceneOwnerHandoffShadowState *state=[observer.shadowStates objectForKey:owner];
        id presenter=state.lastPresenter;
        if (!state.known || !state.continuityValid || state.sequence==0 || presenter==nil ||
            presenter==sourcePresenter || MFSceneOwnerHandoffObjectGetter(presenter,@"scene",NULL)!=scene) continue;
        id identifier=MFSceneOwnerHandoffObjectGetter(presenter,@"identifier",NULL);
        if (![identifier isKindOfClass:NSString.class] ||
            ![identifier hasPrefix:@"SBDeviceApplicationSceneViewController:"]) continue;
        if (MFSceneOwnerHandoffObjectGetter(presenter,@"presentationView",NULL)==nil) continue;
        if (match!=nil && match!=presenter) return nil;
        match=presenter;
    }
    return match;
}

- (BOOL)activatePreparedHandoffForExactScene:(id)scene {
#if !defined(MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY)
    if (!NSThread.isMainThread || scene == nil) return NO;
    if (!self.preparationWorker) return [[self preparationWorkerForScene:scene create:NO] activatePreparedHandoffForExactScene:scene];
    if (![[MFSceneSurfaceHandoffRegistry sharedRegistry] hasPendingClaimForScene:scene] ||
        ![self.retainedLayerTargetSceneTokenV153 isEqualToString:MFSceneOwnerHandoffRuntimeObjectToken(scene)]) return NO;
    NSString *identifier = [@"interactive-" stringByAppendingString:NSUUID.UUID.UUIDString];
    self.targetLayerMatchScheduledGenerationV157=self.retainedLayerPresenterGenerationV154;
    self.targetLayerMatchTransitionIdentifierV157=identifier;
    [self attemptActiveOwnerHandoffV162ForTransitionID:identifier
        generation:self.retainedLayerPresenterGenerationV154 contextId:self.retainedLayerPresenterContextIdV154];
    return [self hasClaimedActiveSceneSurfaceHandoffV164ForScene:scene];
#else
    return NO;
#endif
}

- (BOOL)sourceRejectedForExactScene:(id)scene {
    if (!NSThread.isMainThread || scene == nil) return NO;
    if (!self.preparationWorker) {
        return [[self preparationWorkerForScene:scene create:NO]
            sourceRejectedForExactScene:scene];
    }
    @synchronized (self) {
        return [self.seedRejectedSceneTokenV355 isEqualToString:
            MFSceneOwnerHandoffRuntimeObjectToken(scene)];
    }
}

- (BOOL)refreshSourceForExactScene:(id)scene {
    if (!NSThread.isMainThread || scene == nil) return NO;
    if (!self.preparationWorker) {
        return [[self preparationWorkerForScene:scene create:YES] refreshSourceForExactScene:scene];
    }
    if (!NSThread.isMainThread || scene == nil ||
        [self hasClaimedActiveSceneSurfaceHandoffV164ForScene:scene]) return NO;
    NSDictionary *sourceEvidence = nil;
    id sourcePresenter = nil;
    NSUInteger matches = 0;
    for (id owner in self.shadowStates.keyEnumerator) {
        MFSceneOwnerHandoffShadowState *state = [self.shadowStates objectForKey:owner];
        id presenter = state.lastPresenter;
        if (!state.known || !state.continuityValid || state.sequence == 0 ||
            presenter == nil || MFSceneOwnerHandoffObjectGetter(presenter, @"scene", NULL) != scene) continue;
        NSDictionary *evidence = MFSceneOwnerHandoffPresenterEvidenceV148(presenter);
        NSDictionary *view = evidence[@"viewEvidence"];
        if (![evidence[@"relevantApplicationPresenter"] boolValue] ||
            ![evidence[@"identifier"] containsString:@"SBDeviceApplicationSceneViewController"] ||
            ![view[@"concreteRemoteLayerEvidence"] boolValue] ||
            [view[@"rootWindowToken"] length] == 0) continue;
        sourceEvidence = evidence;
        sourcePresenter = presenter;
        matches += 1;
    }
    if (matches != 1) {
        NSLog(@"[MeiFlow] small-window handoff stage=source-refresh-v298 scene=%@ accepted=0 nativeOwnerCount=%lu route=current-setter-shadow",
            MFSceneOwnerHandoffRuntimeObjectToken(scene), (unsigned long)matches);
        return NO;
    }
    NSDictionary *observation = @{
        @"handoffTransition": @"verified-current-source-refresh",
        @"sceneObject": scene, @"newPresenterEvidence": sourceEvidence,
        @"newPresenterObject": sourcePresenter
    };
    NSDictionary *previous = self.authorizedSourceRefreshObservation;
    self.authorizedSourceRefreshObservation = observation;
    @try {
        [self maybeCreateRetainedLayerTargetV153ForObservation:observation];
        [self maybeCreateInactiveLayerPresenterV154ForObservation:observation];
    } @finally {
        self.authorizedSourceRefreshObservation = previous;
    }
    BOOL prepared = self.retainedLayerTargetV153 != nil &&
        [self.retainedLayerTargetSceneTokenV153 isEqualToString:MFSceneOwnerHandoffRuntimeObjectToken(scene)] &&
        [self.retainedLayerTargetPresenterTokenV153 isEqualToString:sourceEvidence[@"presenterToken"]];
    NSLog(@"[MeiFlow] small-window handoff stage=source-refresh-v298 scene=%@ accepted=%d nativeOwnerCount=1 route=current-setter-shadow setterSynthesized=0 getterReadbackClaimed=0",
        MFSceneOwnerHandoffRuntimeObjectToken(scene), prepared);
    return prepared;
}

- (void)maybeCreateRetainedLayerTargetV153ForObservation:
        (NSDictionary<NSString *, id> *)observation {
    if (!NSThread.isMainThread) {
        return;
    }
    id observedScene = observation[@"sceneObject"];
    observedScene = observedScene == NSNull.null ? nil : observedScene;
    if ([self hasClaimedActiveSceneSurfaceHandoffV164ForScene:
            observedScene]) {
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=claimed-handoff-seed-skipped-v164 kind=layer-target reason=business-session-owns-exact-scene-handoff targetFactoryInvoked=0 presenterCreateInvoked=0 sceneProtectionEnded=0 presenterInvalidated=0 businessMutation=0");
        return;
    }
    NSString *transition = [observation[@"handoffTransition"]
        isKindOfClass:NSString.class] ?
        observation[@"handoffTransition"] : @"";
    NSDictionary<NSString *, id> *newEvidence =
        [observation[@"newPresenterEvidence"]
            isKindOfClass:NSDictionary.class] ?
            observation[@"newPresenterEvidence"] : @{};
    NSDictionary<NSString *, id> *viewEvidence =
        [newEvidence[@"viewEvidence"] isKindOfClass:NSDictionary.class] ?
            newEvidence[@"viewEvidence"] : @{};
    NSString *identifier = [newEvidence[@"identifier"]
        isKindOfClass:NSString.class] ?
        newEvidence[@"identifier"] : @"";
    NSString *rootBoundsValue = [viewEvidence[@"rootBounds"]
        isKindOfClass:NSString.class] ?
        viewEvidence[@"rootBounds"] : @"";
    CGRect rootBounds =
        MFSceneOwnerHandoffRectFromStringV153(rootBoundsValue);
    BOOL eligible =
        ([transition isEqualToString:@"assign-presenter"] ||
         observation == self.authorizedSourceRefreshObservation) &&
        [identifier containsString:
            @"SBDeviceApplicationSceneViewController"] &&
        [newEvidence[@"relevantApplicationPresenter"] boolValue] &&
        [viewEvidence[@"concreteRemoteLayerEvidence"] boolValue] &&
        [viewEvidence[@"rootWindowToken"] length] > 0 &&
        isfinite(rootBounds.size.width) && isfinite(rootBounds.size.height) &&
        rootBounds.size.width > 0.0 && rootBounds.size.height > 0.0;
    if (!eligible) {
        return;
    }

    NSArray<NSDictionary<NSString *, id> *> *layerContexts =
        [viewEvidence[@"layerContextEvidence"] isKindOfClass:NSArray.class] ?
            viewEvidence[@"layerContextEvidence"] : @[];
    NSMutableSet<NSNumber *> *uniqueContextIDs = [NSMutableSet set];
    for (NSDictionary<NSString *, id> *layerEvidence in layerContexts) {
        if (![layerEvidence isKindOfClass:NSDictionary.class] ||
            ![layerEvidence[@"bounds"] isEqualToString:rootBoundsValue]) {
            continue;
        }
        NSDictionary<NSString *, id> *integerGetters =
            [layerEvidence[@"integerGetters"]
                isKindOfClass:NSDictionary.class] ?
                layerEvidence[@"integerGetters"] : @{};
        NSDictionary<NSString *, id> *contextGetter =
            [integerGetters[@"contextId"]
                isKindOfClass:NSDictionary.class] ?
                integerGetters[@"contextId"] : @{};
        NSNumber *value = [contextGetter[@"value"]
            isKindOfClass:NSNumber.class] ?
            contextGetter[@"value"] : nil;
        if ([contextGetter[@"available"] boolValue] &&
            [contextGetter[@"types"] isEqualToString:@"I16@0:8"] &&
            value.unsignedIntValue > 0) {
            [uniqueContextIDs addObject:@(value.unsignedIntValue)];
        }
    }
    id nativePresenter = observation[@"newPresenterObject"];
    nativePresenter = nativePresenter == NSNull.null ? nil : nativePresenter;
    uint32_t nativeContextID = 0;
    NSDictionary *nativeLayerDetails = nil;
    id nativeTarget = MFSceneOwnerHandoffNativeLayerTarget(nativePresenter, observedScene,
        &nativeContextID, &nativeLayerDetails);
    NSArray<NSNumber *> *wholeSceneContextIDs = nil;
    if (uniqueContextIDs.count != 1 && nativeTarget == nil) {
        NSDictionary *wholeSceneDetails = nil;
        wholeSceneContextIDs = MFSceneOwnerHandoffWholeSceneContextIDsV356(
            nativePresenter, observedScene, &wholeSceneDetails);
        if (wholeSceneContextIDs == nil) {
            NSLog(@"[MeiFlow] small-window handoff stage=native-layer-seed-rejected scene=%@ sourceContexts=%lu excludedKeyboardHosts=%@ candidateViewClasses=%@ details=%@ wholeScene=%@",
                MFSceneOwnerHandoffRuntimeObjectToken(observedScene), (unsigned long)uniqueContextIDs.count,
                viewEvidence[@"excludedKeyboardHostCount"] ?: @0,
                viewEvidence[@"candidateViewClasses"] ?: @[], nativeLayerDetails, wholeSceneDetails);
            @synchronized (self) {
                self.seedRejectedSceneTokenV355 = MFSceneOwnerHandoffRuntimeObjectToken(observedScene);
            }
            return;
        }
        // The seed names one verified context of the whole-Scene set; the
        // eventual presenter still hosts every context of the Scene.
        NSLog(@"[MeiFlow] small-window handoff stage=whole-scene-seed-accepted-v356 scene=%@ contexts=%lu",
            MFSceneOwnerHandoffRuntimeObjectToken(observedScene),
            (unsigned long)wholeSceneContextIDs.count);
    }
    uint32_t contextId = nativeTarget != nil ? nativeContextID :
        (wholeSceneContextIDs != nil ? wholeSceneContextIDs.firstObject.unsignedIntValue :
            uniqueContextIDs.anyObject.unsignedIntValue);
    if (contextId > 0) {
        @synchronized (self) {
            if (self.retainedLayerTargetV153 != nil &&
                self.retainedLayerTargetContextIdV153 == contextId &&
                (nativeTarget == nil || self.retainedLayerTargetV153 == nativeTarget) &&
                [self.retainedLayerTargetSceneTokenV153 isEqualToString:newEvidence[@"sceneToken"]] &&
                [self.retainedLayerTargetPresenterTokenV153 isEqualToString:newEvidence[@"presenterToken"]]) {
                return;
            }
        }
    }

    NSString *factoryClass = @"";
    NSString *factoryTypes = @"";
    NSString *exceptionName = @"";
    NSString *exceptionReason = @"";
    id target = nativeTarget ?: MFSceneOwnerHandoffCreateRetainedLayerTargetV153(
        contextId,
        &factoryClass,
        &factoryTypes,
        &exceptionName,
        &exceptionReason
    );
    NSString *sceneToken = [newEvidence[@"sceneToken"]
        isKindOfClass:NSString.class] ? newEvidence[@"sceneToken"] : @"";
    NSString *presenterToken = [newEvidence[@"presenterToken"]
        isKindOfClass:NSString.class] ?
        newEvidence[@"presenterToken"] : @"";
    NSUInteger generation = 0;
    @synchronized (self) {
        if (nativeTarget == nil) self.layerTargetFactoryInvocationCountV153 += 1;
        if (self.retainedLayerTargetV153 != nil) {
            self.layerTargetReleaseCountV153 += 1;
        }
        self.retainedLayerTargetV153 = target;
        if (target != nil) {
            self.seedRejectedSceneTokenV355 = nil;
        }
        self.retainedLayerTargetContextIdV153 =
            target == nil ? 0 : contextId;
        self.retainedLayerTargetSceneTokenV153 =
            target == nil ? @"" : sceneToken;
        self.retainedLayerTargetPresenterTokenV153 =
            target == nil ? @"" : presenterToken;
        self.retainedLayerTargetGenerationV153 += 1;
        generation = self.retainedLayerTargetGenerationV153;
        if (target != nil) {
            if (nativeTarget == nil) self.layerTargetFactorySuccessCountV153 += 1;
        }
    }
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=pre-release-layer-target-v153 phase=create-result transition=%@ identifier=%@ scene=%@ sourcePresenter=%@ sourceBounds=%@ sourceContextId=%u factoryClass=%@ factoryTypes=%@ targetEvidence=%@ exceptionName=%@ exceptionReason=%@ retentionSeconds=%.1f targetFactoryInvoked=%d targetRetained=%d sourcePresenterRetained=0 layerTargetPresenterInvoked=0 ownerSetterInvoked=0 sceneMutationInvoked=0 hostRevealed=0 businessMutation=0",
          transition,
          identifier,
          sceneToken,
          presenterToken,
          rootBoundsValue,
          contextId,
          factoryClass,
          factoryTypes,
          MFSceneOwnerHandoffLayerTargetEvidenceV153(target),
          exceptionName,
          exceptionReason,
          MFSceneOwnerHandoffLayerTargetRetentionSecondsV153,
          nativeTarget == nil,
          target != nil);
    if (nativeTarget != nil) NSLog(@"[MeiFlow] small-window handoff stage=native-layer-set-seeded scene=%@ details=%@",
        sceneToken, nativeLayerDetails);

    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(
            MFSceneOwnerHandoffLayerTargetRetentionSecondsV153 *
            NSEC_PER_SEC)
    ), dispatch_get_main_queue(), ^{
        id retainedTarget = nil;
        uint32_t retainedContextId = 0;
        BOOL released = NO;
        @synchronized (self) {
            if (self.retainedLayerTargetGenerationV153 == generation) {
                retainedTarget = self.retainedLayerTargetV153;
                retainedContextId =
                    self.retainedLayerTargetContextIdV153;
                self.retainedLayerTargetV153 = nil;
                self.retainedLayerTargetContextIdV153 = 0;
                self.retainedLayerTargetSceneTokenV153 = @"";
                self.retainedLayerTargetPresenterTokenV153 = @"";
                if (retainedTarget != nil) {
                    self.layerTargetReleaseCountV153 += 1;
                }
                released = YES;
            }
        }
        if (released) {
            MFVerboseLog(@"[MeiFlow] small-window evidence stage=pre-release-layer-target-v153 phase=bounded-release sourceContextId=%u targetEvidence=%@ retentionSeconds=%.1f targetFactoryInvoked=0 targetRetained=0 sourcePresenterRetained=0 layerTargetPresenterInvoked=0 ownerSetterInvoked=0 sceneMutationInvoked=0 hostRevealed=0 businessMutation=0",
                  retainedContextId,
                  MFSceneOwnerHandoffLayerTargetEvidenceV153(
                      retainedTarget),
                  MFSceneOwnerHandoffLayerTargetRetentionSecondsV153);
        }
    });
}

- (void)logRetainedLayerTargetV153WithPhase:(NSString *)phase
                                  transition:(NSString *)transition
                                    sequence:(NSUInteger)sequence
                                 preEvidence:
        (NSDictionary<NSString *, id> *)preEvidence
                                postEvidence:
        (NSDictionary<NSString *, id> *)postEvidence {
    id target = nil;
    uint32_t contextId = 0;
    NSString *sceneToken = @"";
    NSString *presenterToken = @"";
    NSUInteger generation = 0;
    @synchronized (self) {
        target = self.retainedLayerTargetV153;
        contextId = self.retainedLayerTargetContextIdV153;
        sceneToken = self.retainedLayerTargetSceneTokenV153 ?: @"";
        presenterToken =
            self.retainedLayerTargetPresenterTokenV153 ?: @"";
        generation = self.retainedLayerTargetGenerationV153;
    }
    if (target == nil || contextId == 0) {
        return;
    }
    NSDictionary<NSString *, id> *preView =
        [preEvidence[@"viewEvidence"] isKindOfClass:NSDictionary.class] ?
            preEvidence[@"viewEvidence"] : @{};
    NSDictionary<NSString *, id> *postView =
        [postEvidence[@"viewEvidence"] isKindOfClass:NSDictionary.class] ?
            postEvidence[@"viewEvidence"] : @{};
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=pre-release-layer-target-v153 phase=%@ transition=%@ sequence=%lu generation=%lu sourceScene=%@ sourcePresenter=%@ sourceContextId=%u targetEvidence=%@ prePresenter=%@ preView=%@ preBounds=%@ preRemote=%d preLayerContexts=%@ postPresenter=%@ postView=%@ postBounds=%@ postRemote=%d postLayerContexts=%@ targetFactoryInvoked=0 targetRetained=1 sourcePresenterRetained=0 layerTargetPresenterInvoked=0 ownerSetterInvoked=0 sceneMutationInvoked=0 hostRevealed=0 businessMutation=0",
          phase ?: @"",
          transition ?: @"",
          (unsigned long)sequence,
          (unsigned long)generation,
          sceneToken,
          presenterToken,
          contextId,
          MFSceneOwnerHandoffLayerTargetEvidenceV153(target),
          preEvidence[@"presenterToken"] ?: @"",
          preView[@"rootViewToken"] ?: @"",
          preView[@"rootBounds"] ?: @"",
          [preView[@"concreteRemoteLayerEvidence"] boolValue],
          preView[@"layerContextEvidence"] ?: @[],
          postEvidence[@"presenterToken"] ?: @"",
          postView[@"rootViewToken"] ?: @"",
          postView[@"rootBounds"] ?: @"",
          [postView[@"concreteRemoteLayerEvidence"] boolValue],
          postView[@"layerContextEvidence"] ?: @[]);
}

- (void)maybeCreateInactiveLayerPresenterV154ForObservation:
        (NSDictionary<NSString *, id> *)observation {
    if (!NSThread.isMainThread) {
        return;
    }
    NSString *transition = [observation[@"handoffTransition"]
        isKindOfClass:NSString.class] ?
        observation[@"handoffTransition"] : @"";
    if (![transition isEqualToString:@"assign-presenter"] &&
        observation != self.authorizedSourceRefreshObservation) {
        return;
    }
    id scene = observation[@"sceneObject"];
    scene = scene == NSNull.null ? nil : scene;
    if ([self hasClaimedActiveSceneSurfaceHandoffV164ForScene:scene]) {
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=claimed-handoff-seed-skipped-v164 kind=inactive-presenter reason=business-session-owns-exact-scene-handoff targetFactoryInvoked=0 presenterCreateInvoked=0 sceneProtectionEnded=0 presenterInvalidated=0 businessMutation=0");
        return;
    }
    NSDictionary<NSString *, id> *newEvidence =
        [observation[@"newPresenterEvidence"]
            isKindOfClass:NSDictionary.class] ?
            observation[@"newPresenterEvidence"] : @{};
    NSString *sceneToken = [newEvidence[@"sceneToken"]
        isKindOfClass:NSString.class] ? newEvidence[@"sceneToken"] : @"";
    NSString *presenterToken = [newEvidence[@"presenterToken"]
        isKindOfClass:NSString.class] ?
        newEvidence[@"presenterToken"] : @"";
    id target = nil;
    uint32_t contextId = 0;
    NSUInteger targetGeneration = 0;
    @synchronized (self) {
        target = self.retainedLayerTargetV153;
        contextId = self.retainedLayerTargetContextIdV153;
        targetGeneration = self.retainedLayerTargetGenerationV153;
        BOOL exactSource = target != nil && contextId > 0 &&
            scene != nil && sceneToken.length > 0 &&
            [sceneToken isEqualToString:
                self.retainedLayerTargetSceneTokenV153] &&
            [presenterToken isEqualToString:
                self.retainedLayerTargetPresenterTokenV153];
        if (!exactSource ||
            self.retainedLayerPresenterGenerationV154 ==
                targetGeneration ||
            self.pendingLayerPresenterGenerationV154 ==
                targetGeneration) {
            return;
        }
        self.pendingLayerPresenterGenerationV154 = targetGeneration;
    }

    __weak id weakScene = scene;
    dispatch_async(dispatch_get_main_queue(), ^{
        id exactScene = weakScene;
        id exactTarget = nil;
        BOOL stillCurrent = NO;
        @synchronized (self) {
            exactTarget = self.retainedLayerTargetV153;
            stillCurrent = exactScene != nil && exactTarget == target &&
                self.retainedLayerTargetContextIdV153 == contextId &&
                self.retainedLayerTargetGenerationV153 ==
                    targetGeneration &&
                self.pendingLayerPresenterGenerationV154 ==
                    targetGeneration;
        }
        if (!stillCurrent) {
            @synchronized (self) {
                if (self.pendingLayerPresenterGenerationV154 ==
                        targetGeneration) {
                    self.pendingLayerPresenterGenerationV154 = 0;
                }
            }
            return;
        }
        if ([self hasClaimedActiveSceneSurfaceHandoffV164ForScene:
                exactScene]) {
            @synchronized (self) {
                if (self.pendingLayerPresenterGenerationV154 ==
                        targetGeneration) {
                    self.pendingLayerPresenterGenerationV154 = 0;
                }
            }
            MFVerboseLog(@"[MeiFlow] small-window evidence stage=claimed-handoff-seed-skipped-v164 kind=inactive-presenter-next-turn reason=business-session-owns-exact-scene-handoff targetFactoryInvoked=0 presenterCreateInvoked=0 sceneProtectionEnded=0 presenterInvalidated=0 businessMutation=0");
            return;
        }

        NSString *managerGetterTypes = @"";
        id presentationManager = MFSceneOwnerHandoffObjectGetter(
            exactScene, @"uiPresentationManager", &managerGetterTypes
        );
        NSString *managerSceneTypes = @"";
        id managerScene = MFSceneOwnerHandoffObjectGetter(
            presentationManager, @"scene", &managerSceneTypes
        );
        BOOL managerSceneExact = presentationManager != nil &&
            [managerGetterTypes isEqualToString:@"@16@0:8"] &&
            [managerSceneTypes isEqualToString:@"@16@0:8"] &&
            managerScene == exactScene;
        NSString *identifier = [NSString stringWithFormat:
            @"meiflow-pre-release-layer-%u-%lu",
            contextId, (unsigned long)targetGeneration];
        NSString *managerClass = @"";
        NSString *createTypes = @"";
        BOOL createInvoked = NO;
        NSString *exceptionName = @"";
        NSString *exceptionReason = @"";
        id presenter = managerSceneExact ?
            MFSceneOwnerHandoffCreateInactiveLayerPresenterV154(
                presentationManager,
                exactTarget,
                identifier,
                &managerClass,
                &createTypes,
                &createInvoked,
                &exceptionName,
                &exceptionReason
            ) : nil;
        id replacedPresenter = nil;
        uint32_t replacedPresenterContextId = 0;
        BOOL replacedActivateInvoked = NO;
        NSString *replacedSceneProtectionLeaseToken = @"";
        BOOL replacedSceneProtectionActive = NO;
        @synchronized (self) {
            replacedPresenter = self.retainedLayerPresenterV154;
            replacedPresenterContextId =
                self.retainedLayerPresenterContextIdV154;
            replacedActivateInvoked =
                self.activeOwnerActivateInvokedV162;
            replacedSceneProtectionLeaseToken =
                self.activeSceneProtectionLeaseTokenV162 ?: @"";
            replacedSceneProtectionActive =
                self.activeSceneProtectionActiveV162;
            self.retainedLayerPresenterV154 = presenter;
            self.retainedLayerPresenterIdentifierV154 =
                presenter == nil ? @"" : identifier;
            self.retainedLayerPresenterContextIdV154 =
                presenter == nil ? 0 : contextId;
            self.retainedLayerPresenterGenerationV154 =
                presenter == nil ? 0 : targetGeneration;
            self.retainedLayerPresenterCreatedAtV154 =
                presenter == nil ? nil : [NSDate date];
            self.pendingLayerPresenterGenerationV154 = 0;
            self.activeOwnerPendingGenerationV162 = 0;
            self.activeOwnerActivateInvokedV162 = NO;
            self.activeOwnerActivateSucceededV162 = NO;
            self.activeOwnerCurrentV162 = NO;
            self.activeOwnerCleanupStartedV162 = NO;
            self.activeOwnerSourceOwnerV162 = nil;
            self.activeOwnerSourceOwnerTokenV162 = @"";
            self.activeOwnerSourceReleasedV162 = NO;
            self.activeOwnerTokenV162 = @"";
            self.activeOwnerTransitionIdentifierV162 = @"";
            self.activeSceneProtectionLeaseTokenV162 = @"";
            self.activeSceneProtectionActiveV162 = NO;
            if (createInvoked) {
                self.layerPresenterCreateCountV154 += 1;
            }
            if (presenter != nil) {
                self.layerPresenterCreateSuccessCountV154 += 1;
            }
        }
        if (replacedPresenter != nil && replacedPresenter != presenter) {
            BOOL sceneProtectionEnded = !replacedSceneProtectionActive ||
                [[MFSceneTaskLifecycleBridge sharedBridge]
                    stopProtectingSceneLeaseToken:
                        replacedSceneProtectionLeaseToken
                                          reason:
                        @"active-owner-replaced-cleanup"];
            if (replacedSceneProtectionActive && sceneProtectionEnded) {
                @synchronized (self) {
                    self.activeSceneProtectionEndCountV162 += 1;
                }
            }
            NSString *deactivateTypes = @"";
            BOOL deactivateInvoked = NO;
            NSString *deactivateExceptionName = @"";
            NSString *deactivateExceptionReason = @"";
            BOOL deactivated = !replacedActivateInvoked ||
                MFSceneOwnerHandoffSendVoidExactV162(
                    replacedPresenter,
                    "deactivate",
                    &deactivateTypes,
                    &deactivateInvoked,
                    &deactivateExceptionName,
                    &deactivateExceptionReason
                );
            NSString *invalidateTypes = @"";
            BOOL invalidateInvoked = NO;
            NSString *invalidateExceptionName = @"";
            NSString *invalidateExceptionReason = @"";
            BOOL invalidated =
                MFSceneOwnerHandoffInvalidateInactivePresenterV154(
                    replacedPresenter,
                    &invalidateTypes,
                    &invalidateInvoked,
                    &invalidateExceptionName,
                    &invalidateExceptionReason
                );
            @synchronized (self) {
                if (invalidated) {
                    self.layerPresenterInvalidateCountV154 += 1;
                } else {
                    self.layerPresenterInvalidateFailureCountV154 += 1;
                }
            }
            MFVerboseLog(@"[MeiFlow] small-window evidence stage=active-owner-handoff-v162 phase=replaced-cleanup contextId=%u presenter=%@ activateWasInvoked=%d sceneProtectionWasActive=%d sceneProtectionEnded=%d deactivateTypes=%@ deactivateInvoked=%d deactivateSucceeded=%d deactivateExceptionName=%@ deactivateExceptionReason=%@ invalidateTypes=%@ invalidateInvoked=%d invalidateSucceeded=%d invalidateExceptionName=%@ invalidateExceptionReason=%@ businessMutation=bounded-scene-protection-owner-cleanup",
                  replacedPresenterContextId,
                  MFSceneOwnerHandoffRuntimeObjectToken(replacedPresenter),
                  replacedActivateInvoked,
                  replacedSceneProtectionActive,
                  sceneProtectionEnded,
                  deactivateTypes,
                  deactivateInvoked,
                  deactivated,
                  deactivateExceptionName,
                  deactivateExceptionReason,
                  invalidateTypes,
                  invalidateInvoked,
                  invalidated,
                  invalidateExceptionName,
                  invalidateExceptionReason);
            MFVerboseLog(@"[MeiFlow] small-window evidence stage=pre-release-layer-presenter-v154 phase=replaced-cleanup sourceContextId=%u presenterEvidence=%@ invalidateTypes=%@ invalidateSucceeded=%d invalidateExceptionName=%@ invalidateExceptionReason=%@ exactInvalidateInvoked=%d presenterCreateInvoked=0 presenterRetained=0 presenterActivated=0 activateInvoked=0 modifyPresentationContextInvoked=0 sourcePresenterRetained=0 ownerSetterInvoked=0 sceneMutationInvoked=0 hostRevealed=0 businessMutation=0",
                  replacedPresenterContextId,
                  MFSceneOwnerHandoffInactivePresenterEvidenceV154(
                      replacedPresenter),
                  invalidateTypes,
                  invalidated,
                  invalidateExceptionName,
                  invalidateExceptionReason,
                  invalidateInvoked);
        }
        id createdPresentationView = MFSceneOwnerHandoffObjectGetter(
            presenter, @"presentationView", NULL
        );
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=scene-layer-target-match-v157 phase=presenter-retained kind=summary generation=%lu contextId=%u sourceScene=%@ sourcePresenter=%@ managerClass=%@ managerGetterTypes=%@ managerSceneTypes=%@ managerSceneExact=%d createTypes=%@ createInvoked=%d createSucceeded=%d presenter=%@ presenterClass=%@ identifier=%@ presentationView=%@ presentationViewClass=%@ presentationViewBounds=%@ activateInvoked=0 deactivateInvoked=0 ownerSetterInvoked=0 businessMutation=0",
              (unsigned long)targetGeneration,
              contextId,
              sceneToken,
              presenterToken,
              managerClass,
              managerGetterTypes,
              managerSceneTypes,
              managerSceneExact,
              createTypes,
              createInvoked,
              presenter != nil,
              MFSceneOwnerHandoffRuntimeObjectToken(presenter),
              MFSceneOwnerHandoffRuntimeClassToken(presenter),
              identifier,
              MFSceneOwnerHandoffRuntimeObjectToken(createdPresentationView),
              MFSceneOwnerHandoffRuntimeClassToken(createdPresentationView),
              MFSceneOwnerHandoffRectGetter(
                  createdPresentationView, @"bounds", NULL));
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=pre-release-layer-presenter-v154 phase=create-result sourceContextId=%u targetEvidence=%@ sourceScene=%@ sourcePresenter=%@ managerClass=%@ managerGetterTypes=%@ managerSceneTypes=%@ managerSceneExact=%d createTypes=%@ identifier=%@ presenterEvidence=%@ exceptionName=%@ exceptionReason=%@ retentionSeconds=%.1f presenterCreateInvoked=%d presenterRetained=%d presenterActivated=0 activateInvoked=0 modifyPresentationContextInvoked=0 presentationViewFrameMutated=0 sourcePresenterRetained=0 ownerSetterInvoked=0 sceneMutationInvoked=0 hostRevealed=0 businessMutation=0",
              contextId,
              MFSceneOwnerHandoffLayerTargetEvidenceV153(exactTarget),
              sceneToken,
              presenterToken,
              managerClass,
              managerGetterTypes,
              managerSceneTypes,
              managerSceneExact,
              createTypes,
              identifier,
              MFSceneOwnerHandoffInactivePresenterEvidenceV154(
                  presenter),
              exceptionName,
              exceptionReason,
              MFSceneOwnerHandoffInactivePresenterRetentionSecondsV154,
              createInvoked,
              presenter != nil);

        if (presenter == nil) {
            return;
        }
#if !defined(MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY)
        NSString *assignmentTransitionIdentifier = [NSString stringWithFormat:
            @"assignment-time-v182-%u-%lu",
            contextId,
            (unsigned long)targetGeneration];
        __weak typeof(self) weakSelf = self;
        dispatch_block_t assignmentActivation = [^{
            MFSceneOwnerHandoffController *strongSelf = weakSelf;
            if (strongSelf == nil) {
                return;
            }
            BOOL current = NO;
            @synchronized (strongSelf) {
                current = strongSelf.retainedLayerPresenterV154 == presenter &&
                    strongSelf.retainedLayerPresenterGenerationV154 ==
                        targetGeneration &&
                    strongSelf.retainedLayerPresenterContextIdV154 ==
                        contextId &&
                    !strongSelf.activeOwnerActivateInvokedV162 &&
                    !strongSelf.activeSceneProtectionActiveV162;
                if (current) {
                    strongSelf.targetLayerMatchScheduledGenerationV157 =
                        targetGeneration;
                    strongSelf.targetLayerMatchTransitionIdentifierV157 =
                        assignmentTransitionIdentifier;
                }
            }
            NSLog(@"[MeiFlow] small-window handoff stage=assignment-activation-authorized-v182 transitionID=%@ generation=%lu contextId=%u scene=%@ presenter=%@ current=%d waiterArmedBeforeActivation=1 sourceOwnerReleaseRequested=0 businessMutation=%@",
                  assignmentTransitionIdentifier,
                  (unsigned long)targetGeneration,
                  contextId,
                  MFSceneOwnerHandoffRuntimeObjectToken(exactScene),
                  MFSceneOwnerHandoffRuntimeObjectToken(presenter),
                  current,
                  current ? @"assignment-time-owner-activation" : @"0");
            if (current) {
                [strongSelf attemptActiveOwnerHandoffV162ForTransitionID:
                    assignmentTransitionIdentifier
                                                      generation:
                    targetGeneration
                                                       contextId:contextId];
            }
        } copy];
        MFSceneSurfaceHandoffRegistry *handoffRegistry =
            [MFSceneSurfaceHandoffRegistry sharedRegistry];
        BOOL assignmentSourceOffered =
            [handoffRegistry
                offerAssignmentSourceForReservedScene:exactScene
                                          activation:assignmentActivation];
        BOOL coldAssignmentSourceOffered = NO;
        BOOL coldCandidateEvaluated = NO;
        if (!assignmentSourceOffered) {
            NSString *pendingColdBundleIdentifier =
                handoffRegistry.pendingColdReservationBundleIdentifier;
            NSInteger pendingColdTargetAspect =
                handoffRegistry.pendingColdReservationTargetAspectValue;
            if (pendingColdBundleIdentifier.length > 0) {
                coldCandidateEvaluated = YES;
                Method clientProcessMethod = class_getInstanceMethod(
                    [exactScene class], NSSelectorFromString(@"clientProcess"));
                BOOL clientProcessGetterValid =
                    MFSceneOwnerHandoffObjectGetterContract(
                        clientProcessMethod);
                NSString *clientProcessTypes =
                    MFSceneOwnerHandoffRuntimeMethodTypes(clientProcessMethod);
                id clientProcess = clientProcessGetterValid ?
                    MFSceneOwnerHandoffObjectGetter(
                        exactScene, @"clientProcess", NULL) : nil;

                Method processBundleMethod = clientProcess == nil ? NULL :
                    class_getInstanceMethod(
                        [clientProcess class],
                        NSSelectorFromString(@"bundleIdentifier"));
                BOOL processBundleGetterValid =
                    MFSceneOwnerHandoffObjectGetterContract(
                        processBundleMethod);
                NSString *processBundleTypes =
                    MFSceneOwnerHandoffRuntimeMethodTypes(processBundleMethod);
                id processBundleValue = processBundleGetterValid ?
                    MFSceneOwnerHandoffObjectGetter(
                        clientProcess, @"bundleIdentifier", NULL) : nil;
                NSString *processBundleIdentifier =
                    [processBundleValue isKindOfClass:NSString.class] ?
                        processBundleValue : @"";

                Method sceneIdentifierMethod = class_getInstanceMethod(
                    [exactScene class], NSSelectorFromString(@"identifier"));
                BOOL sceneIdentifierGetterValid =
                    MFSceneOwnerHandoffObjectGetterContract(
                        sceneIdentifierMethod);
                NSString *sceneIdentifierTypes =
                    MFSceneOwnerHandoffRuntimeMethodTypes(sceneIdentifierMethod);
                id sceneIdentifierValue = sceneIdentifierGetterValid ?
                    MFSceneOwnerHandoffObjectGetter(
                        exactScene, @"identifier", NULL) : nil;
                NSString *sceneIdentifier =
                    [sceneIdentifierValue isKindOfClass:NSString.class] ?
                        sceneIdentifierValue : @"";
                NSString *expectedScenePrefix = [NSString stringWithFormat:
                    @"sceneID:%@-", pendingColdBundleIdentifier];

                CGRect nativeSourceBounds = (CGRect){
                    .origin = {0.0, 0.0},
                    .size = {0.0, 0.0}
                };
                NSString *nativeSourceBoundsTypes = @"";
                BOOL nativeSourceBoundsValid =
                    MFSceneOwnerHandoffRectValue(
                        createdPresentationView,
                        @"bounds",
                        &nativeSourceBounds,
                        &nativeSourceBoundsTypes);
                BOOL targetAspectMatches = nativeSourceBoundsValid &&
                    ((pendingColdTargetAspect == 1 &&
                      CGRectGetHeight(nativeSourceBounds) >
                        CGRectGetWidth(nativeSourceBounds)) ||
                     (pendingColdTargetAspect == 2 &&
                      CGRectGetWidth(nativeSourceBounds) >
                        CGRectGetHeight(nativeSourceBounds)));
                MFSmallWindowColdOwnerCandidateInputs coldCandidateInputs = {
                    .reservationPresent = true,
                    .scenePresent = exactScene != nil,
                    .presenterPresent = presenter != nil,
                    .presentationViewPresent =
                        createdPresentationView != nil,
                    .clientProcessGetterValid =
                        clientProcessGetterValid,
                    .clientProcessPresent = clientProcess != nil,
                    .processBundleGetterValid =
                        processBundleGetterValid,
                    .processBundleMatches =
                        [processBundleIdentifier isEqualToString:
                            pendingColdBundleIdentifier],
                    .sceneIdentifierGetterValid =
                        sceneIdentifierGetterValid,
                    .sceneIdentifierMatches =
                        [sceneIdentifier hasPrefix:expectedScenePrefix],
                    .targetAspectMatches = targetAspectMatches
                };
                BOOL candidateEligible =
                    MFSmallWindowColdOwnerCandidateIsEligible(
                        coldCandidateInputs);
                if (candidateEligible) {
                    coldAssignmentSourceOffered = [handoffRegistry
                        offerAssignmentSourceForColdScene:exactScene
                        bundleIdentifier:pendingColdBundleIdentifier
                        nativeSourceSize:nativeSourceBounds.size
                        activation:assignmentActivation];
                }
                if (!coldAssignmentSourceOffered &&
                    [sceneIdentifier hasPrefix:expectedScenePrefix]) {
                    NSLog(@"[MeiFlow] small-window handoff stage=cold-bootstrap-candidate-rejected-v185 bundle=%@ generation=%lu scene=%@ presenter=%@ targetAspect=%ld clientProcessGetterValid=%d clientProcessTypes=%@ clientProcessPresent=%d processBundleGetterValid=%d processBundleTypes=%@ processBundleMatches=%d sceneIdentifierGetterValid=%d sceneIdentifierTypes=%@ sceneIdentifierMatches=%d presentationViewPresent=%d nativeBoundsValid=%d nativeBoundsTypes=%@ nativeWidth=%.3f nativeHeight=%.3f targetAspectMatches=%d candidateEligible=%d registryAccepted=0 ownerMutation=0 businessMutation=0",
                          pendingColdBundleIdentifier,
                          (unsigned long)targetGeneration,
                          MFSceneOwnerHandoffRuntimeObjectToken(exactScene),
                          MFSceneOwnerHandoffRuntimeObjectToken(presenter),
                          (long)pendingColdTargetAspect,
                          clientProcessGetterValid,
                          clientProcessTypes,
                          clientProcess != nil,
                          processBundleGetterValid,
                          processBundleTypes,
                          coldCandidateInputs.processBundleMatches,
                          sceneIdentifierGetterValid,
                          sceneIdentifierTypes,
                          coldCandidateInputs.sceneIdentifierMatches,
                          createdPresentationView != nil,
                          nativeSourceBoundsValid,
                          nativeSourceBoundsTypes,
                          nativeSourceBounds.size.width,
                          nativeSourceBounds.size.height,
                          targetAspectMatches,
                          candidateEligible);
                }
            }
        }
        NSLog(@"[MeiFlow] small-window handoff stage=assignment-source-admission-v182 transitionID=%@ generation=%lu contextId=%u scene=%@ sourcePresenter=%@ retainedPresenter=%@ sourceBounds=%@ offered=%d coldCandidateEvaluated=%d coldOffered=%d anyReservationOffered=%d reservationRequired=1 activationInvoked=0 ownerSetterInvoked=0 businessMutation=0",
              assignmentTransitionIdentifier,
              (unsigned long)targetGeneration,
              contextId,
              MFSceneOwnerHandoffRuntimeObjectToken(exactScene),
              presenterToken,
              MFSceneOwnerHandoffRuntimeObjectToken(presenter),
              MFSceneOwnerHandoffRectGetter(
                  createdPresentationView, @"bounds", NULL),
              assignmentSourceOffered,
              coldCandidateEvaluated,
              coldAssignmentSourceOffered,
              assignmentSourceOffered || coldAssignmentSourceOffered);
#endif
        dispatch_after(dispatch_time(
            DISPATCH_TIME_NOW,
            (int64_t)(
                MFSceneOwnerHandoffInactivePresenterRetentionSecondsV154 *
                NSEC_PER_SEC)
        ), dispatch_get_main_queue(), ^{
            BOOL activeExperiment = NO;
            @synchronized (self) {
                activeExperiment =
                    self.retainedLayerPresenterGenerationV154 ==
                        targetGeneration &&
                    self.retainedLayerPresenterV154 == presenter &&
                    self.activeOwnerAttemptedGenerationV162 ==
                        targetGeneration &&
                    self.activeOwnerActivateInvokedV162 &&
                    !self.activeOwnerCleanupStartedV162;
            }
            if (activeExperiment) {
                [self cleanupActiveOwnerV162ForGeneration:targetGeneration
                                                   reason:
                    @"bounded-retention-expired"];
                return;
            }
            id retainedPresenter = nil;
            BOOL releaseCurrent = NO;
            NSString *transitionIdentifier = @"";
            @synchronized (self) {
                releaseCurrent =
                    self.retainedLayerPresenterGenerationV154 ==
                        targetGeneration &&
                    self.retainedLayerPresenterV154 == presenter;
                if (releaseCurrent) {
                    retainedPresenter = self.retainedLayerPresenterV154;
                    transitionIdentifier =
                        self.targetLayerMatchTransitionIdentifierV157 ?: @"";
                }
            }
            if (!releaseCurrent) {
                return;
            }
            NSDictionary<NSString *, id> *beforeEvidence =
                MFSceneOwnerHandoffInactivePresenterEvidenceV154(
                    retainedPresenter);
            NSString *invalidateTypes = @"";
            BOOL invalidateInvoked = NO;
            NSString *invalidateExceptionName = @"";
            NSString *invalidateExceptionReason = @"";
            BOOL invalidated =
                MFSceneOwnerHandoffInvalidateInactivePresenterV154(
                    retainedPresenter,
                    &invalidateTypes,
                    &invalidateInvoked,
                    &invalidateExceptionName,
                    &invalidateExceptionReason
                );
            @synchronized (self) {
                if (invalidated) {
                    self.layerPresenterInvalidateCountV154 += 1;
                } else {
                    self.layerPresenterInvalidateFailureCountV154 += 1;
                }
                if (self.retainedLayerPresenterGenerationV154 ==
                        targetGeneration &&
                    self.retainedLayerPresenterV154 == retainedPresenter) {
                    self.retainedLayerPresenterV154 = nil;
                    self.retainedLayerPresenterIdentifierV154 = @"";
                    self.retainedLayerPresenterContextIdV154 = 0;
                    self.retainedLayerPresenterGenerationV154 = 0;
                    self.retainedLayerPresenterCreatedAtV154 = nil;
                    self.activeOwnerPendingGenerationV162 = 0;
                    self.activeOwnerActivateInvokedV162 = NO;
                    self.activeOwnerActivateSucceededV162 = NO;
                    self.activeOwnerCurrentV162 = NO;
                    self.activeOwnerCleanupStartedV162 = NO;
                    self.activeOwnerSourceOwnerV162 = nil;
                    self.activeOwnerSourceOwnerTokenV162 = @"";
                    self.activeOwnerSourceReleasedV162 = NO;
                    self.activeOwnerTokenV162 = @"";
                    self.activeOwnerTransitionIdentifierV162 = @"";
                    self.activeSceneProtectionLeaseTokenV162 = @"";
                    self.activeSceneProtectionActiveV162 = NO;
                }
            }
            MFVerboseLog(@"[MeiFlow] small-window evidence stage=scene-layer-target-match-v157 phase=bounded-cleanup kind=summary transitionID=%@ generation=%lu contextId=%u presenter=%@ activateInvoked=0 deactivateInvoked=0 invalidateTypes=%@ invalidateInvoked=%d invalidateSucceeded=%d invalidateExceptionName=%@ invalidateExceptionReason=%@ presenterRetained=0 ownerSetterInvoked=0 businessMutation=bounded-cleanup-only",
                  transitionIdentifier,
                  (unsigned long)targetGeneration,
                  contextId,
                  MFSceneOwnerHandoffRuntimeObjectToken(retainedPresenter),
                  invalidateTypes,
                  invalidateInvoked,
                  invalidated,
                  invalidateExceptionName,
                  invalidateExceptionReason);
            MFVerboseLog(@"[MeiFlow] small-window evidence stage=pre-release-layer-presenter-v154 phase=bounded-invalidate sourceContextId=%u presenterEvidence=%@ invalidateTypes=%@ invalidateSucceeded=%d invalidateExceptionName=%@ invalidateExceptionReason=%@ retentionSeconds=%.1f exactInvalidateInvoked=%d presenterCreateInvoked=0 presenterRetained=0 presenterActivated=0 activateInvoked=0 modifyPresentationContextInvoked=0 presentationViewFrameMutated=0 sourcePresenterRetained=0 ownerSetterInvoked=0 sceneMutationInvoked=0 hostRevealed=0 businessMutation=bounded-cleanup-only",
                  contextId,
                  beforeEvidence,
                  invalidateTypes,
                  invalidated,
                  invalidateExceptionName,
                  invalidateExceptionReason,
                  MFSceneOwnerHandoffInactivePresenterRetentionSecondsV154,
                  invalidateInvoked);
        });
    });
}

- (void)logRetainedLayerPresenterV154WithPhase:(NSString *)phase
                                    transition:(NSString *)transition
                                      sequence:(NSUInteger)sequence {
    id presenter = nil;
    NSString *identifier = @"";
    NSUInteger generation = 0;
    @synchronized (self) {
        presenter = self.retainedLayerPresenterV154;
        identifier = self.retainedLayerPresenterIdentifierV154 ?: @"";
        generation = self.retainedLayerPresenterGenerationV154;
    }
    if (presenter == nil || generation == 0) {
        return;
    }
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=pre-release-layer-presenter-v154 phase=%@ transition=%@ sequence=%lu generation=%lu identifier=%@ presenterEvidence=%@ presenterCreateInvoked=0 presenterRetained=1 presenterActivated=0 activateInvoked=0 modifyPresentationContextInvoked=0 presentationViewFrameMutated=0 sourcePresenterRetained=0 ownerSetterInvoked=0 sceneMutationInvoked=0 hostRevealed=0 businessMutation=0",
          phase ?: @"",
          transition ?: @"",
          (unsigned long)sequence,
          (unsigned long)generation,
          identifier,
          MFSceneOwnerHandoffInactivePresenterEvidenceV154(presenter));
}

- (BOOL)resolveSourceOwnerV157:(id *)ownerOut
                      presenter:(id *)presenterOut
                       sequence:(NSUInteger *)sequenceOut {
    id resolvedOwner = nil;
    id resolvedPresenter = nil;
    NSUInteger resolvedSequence = 0;
    NSUInteger matches = 0;
    NSString *requiredPresenterToken = @"";
    @synchronized (self) {
        requiredPresenterToken =
            self.retainedLayerTargetPresenterTokenV153 ?: @"";
        NSEnumerator *owners = self.shadowStates.keyEnumerator;
        for (id owner in owners) {
            MFSceneOwnerHandoffShadowState *state =
                [self.shadowStates objectForKey:owner];
            id presenter = state.lastPresenter;
            if (!state.known || !state.continuityValid ||
                owner == nil || presenter == nil ||
                ![MFSceneOwnerHandoffRuntimeObjectToken(presenter)
                    isEqualToString:requiredPresenterToken]) {
                continue;
            }
            matches += 1;
            resolvedOwner = owner;
            resolvedPresenter = presenter;
            resolvedSequence = state.sequence;
        }
    }
    BOOL unique = matches == 1 && resolvedOwner != nil &&
        resolvedPresenter != nil;
    if (ownerOut != NULL) {
        *ownerOut = unique ? resolvedOwner : nil;
    }
    if (presenterOut != NULL) {
        *presenterOut = unique ? resolvedPresenter : nil;
    }
    if (sequenceOut != NULL) {
        *sequenceOut = unique ? resolvedSequence : 0;
    }
    return unique;
}

- (void)recordSceneLayerTargetMatchV157ForPresenter:(id)presenter
                                         phase:(NSString *)phase
                                  transitionID:(NSString *)transitionID
                                    generation:(NSUInteger)generation
                                     contextId:(uint32_t)contextId
                                    ownerToken:(NSString *)ownerToken {
    id target = nil;
    BOOL generationCurrent = NO;
    @synchronized (self) {
        generationCurrent = generation > 0 && contextId > 0 &&
            self.retainedLayerTargetV153 != nil &&
            self.retainedLayerPresenterV154 != nil &&
            self.retainedLayerPresenterGenerationV154 == generation &&
            self.retainedLayerPresenterContextIdV154 == contextId;
        target = generationCurrent ? self.retainedLayerTargetV153 : nil;
    }
    NSString *presentationViewTypes = @"";
    id presentationView = generationCurrent ?
        MFSceneOwnerHandoffObjectGetter(
            presenter, @"presentationView", &presentationViewTypes
        ) : nil;
    NSString *sceneTypes = @"";
    id scene = generationCurrent ? MFSceneOwnerHandoffObjectGetter(
        presenter, @"scene", &sceneTypes
    ) : nil;
    NSString *layerManagerTypes = @"";
    id layerManager = MFSceneOwnerHandoffObjectGetter(
        scene, @"layerManager", &layerManagerTypes
    );
    NSString *layersTypes = @"";
    id layers = MFSceneOwnerHandoffObjectGetter(
        layerManager, @"layers", &layersTypes
    );
    static NSUInteger const maximumSceneLayers = 16;
    NSMutableArray *sceneLayers = [NSMutableArray array];
    NSUInteger observedSceneLayerCount = 0;
    if ([layers conformsToProtocol:@protocol(NSFastEnumeration)]) {
        for (id layer in layers) {
            observedSceneLayerCount += 1;
            if (layer != nil && sceneLayers.count < maximumSceneLayers) {
                [sceneLayers addObject:layer];
            }
        }
    }
    NSArray *hostLayers =
        MFSceneOwnerHandoffLayerHostCandidatesV157(presentationView);
    NSUInteger invokedCount = 0;
    NSUInteger matchedCount = 0;
    NSUInteger exceptionCount = 0;
    NSUInteger exactContextIDCount = 0;
    NSUInteger matcherEligibleCount = 0;
    NSString *matchesLayerTypes = @"";
    for (NSUInteger index = 0; index < sceneLayers.count; index += 1) {
        id sceneLayer = sceneLayers[index];
        NSDictionary<NSString *, id> *contextIDEvidence =
            MFSceneOwnerHandoffIntegerGetterEvidenceV152(
                sceneLayer, @"contextID"
            );
        NSDictionary<NSString *, id> *contextIdEvidence =
            MFSceneOwnerHandoffIntegerGetterEvidenceV152(
                sceneLayer, @"contextId"
            );
        BOOL contextIDExact =
            [contextIDEvidence[@"available"] boolValue] &&
            [contextIDEvidence[@"types"] isEqualToString:@"I16@0:8"] &&
            [contextIDEvidence[@"value"] unsignedIntValue] == contextId;
        BOOL matcherEligible =
            [contextIDEvidence[@"available"] boolValue] &&
            [contextIDEvidence[@"types"] isEqualToString:@"I16@0:8"];
        if (contextIDExact) {
            exactContextIDCount += 1;
        }
        if (matcherEligible) {
            matcherEligibleCount += 1;
        }
        NSString *types = @"";
        BOOL invoked = NO;
        NSString *exceptionName = @"";
        NSString *exceptionReason = @"";
        BOOL matched = matcherEligible ?
            MFSceneOwnerHandoffMatchLayerTargetV157(
                target,
                sceneLayer,
                &types,
                &invoked,
                &exceptionName,
                &exceptionReason
            ) : NO;
        if (!matcherEligible) {
            types = MFSceneOwnerHandoffRuntimeMethodTypes(
                class_getInstanceMethod(
                    [target class], sel_registerName("matchesLayer:")));
        }
        if (matchesLayerTypes.length == 0) {
            matchesLayerTypes = types ?: @"";
        }
        if (invoked) {
            invokedCount += 1;
        }
        if (matched) {
            matchedCount += 1;
        }
        if (exceptionName.length > 0) {
            exceptionCount += 1;
        }
        NSString *identifierTypes = @"";
        id identifier = MFSceneOwnerHandoffObjectGetter(
            sceneLayer, @"identifier", &identifierTypes
        );
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=scene-layer-target-match-v157 phase=%@ kind=scene-layer-candidate transitionID=%@ generation=%lu contextId=%u owner=%@ sourcePresenter=%@ scene=%@ layerManager=%@ target=%@ index=%lu sceneLayer=%@ sceneLayerClass=%@ hierarchy=%@ identifier=%@ identifierTypes=%@ contextIDAvailable=%d contextIDTypes=%@ contextIDValue=%llu contextIDExact=%d contextIdAvailable=%d contextIdTypes=%@ contextIdValue=%llu matcherEligible=%d matchesLayerTypes=%@ matchesLayerInvoked=%d matchesLayer=%d exceptionName=%@ exceptionReason=%@ activateInvoked=0 deactivateInvoked=0 ownerSetterInvoked=0 sceneMutationInvoked=0 frameMutationInvoked=0 hostRevealed=0 businessMutation=0",
              phase ?: @"",
              transitionID ?: @"",
              (unsigned long)generation,
              contextId,
              ownerToken ?: @"",
              MFSceneOwnerHandoffRuntimeObjectToken(presenter),
              MFSceneOwnerHandoffRuntimeObjectToken(scene),
              MFSceneOwnerHandoffRuntimeObjectToken(layerManager),
              MFSceneOwnerHandoffRuntimeObjectToken(target),
              (unsigned long)index,
              MFSceneOwnerHandoffRuntimeObjectToken(sceneLayer),
              MFSceneOwnerHandoffRuntimeClassToken(sceneLayer),
              MFSceneOwnerHandoffClassHierarchyV153(
                  [sceneLayer class]),
              [identifier isKindOfClass:NSString.class] ? identifier : @"",
              identifierTypes,
              [contextIDEvidence[@"available"] boolValue],
              contextIDEvidence[@"types"] ?: @"",
              [contextIDEvidence[@"value"] unsignedLongLongValue],
              contextIDExact,
              [contextIdEvidence[@"available"] boolValue],
              contextIdEvidence[@"types"] ?: @"",
              [contextIdEvidence[@"value"] unsignedLongLongValue],
              matcherEligible,
              types,
              invoked,
              matched,
              exceptionName,
              exceptionReason);
    }
    NSUInteger exactHostContextCount = 0;
    for (NSUInteger index = 0; index < hostLayers.count; index += 1) {
        id hostLayer = hostLayers[index];
        NSDictionary<NSString *, id> *hostContext =
            MFSceneOwnerHandoffHostContextGetterEvidenceV157(hostLayer);
        BOOL hostContextExact =
            [hostContext[@"available"] boolValue] &&
            [hostContext[@"types"] isEqualToString:@"I16@0:8"] &&
            [hostContext[@"value"] unsignedIntValue] == contextId;
        if (hostContextExact) {
            exactHostContextCount += 1;
        }
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=scene-layer-target-match-v157 phase=%@ kind=host-correlation transitionID=%@ generation=%lu contextId=%u index=%lu hostLayer=%@ hostClass=%@ frame=%@ bounds=%@ contextGetter=%@ contextTypes=%@ contextAvailable=%d contextValue=%llu contextExact=%d matchesLayerInvoked=0 matchesLayer=0 exceptionName= exceptionReason= activateInvoked=0 deactivateInvoked=0 ownerSetterInvoked=0 businessMutation=0",
              phase ?: @"",
              transitionID ?: @"",
              (unsigned long)generation,
              contextId,
              (unsigned long)index,
              MFSceneOwnerHandoffRuntimeObjectToken(hostLayer),
              MFSceneOwnerHandoffRuntimeClassToken(hostLayer),
              MFSceneOwnerHandoffRectGetter(hostLayer, @"frame", NULL),
              MFSceneOwnerHandoffRectGetter(hostLayer, @"bounds", NULL),
              hostContext[@"name"] ?: @"",
              hostContext[@"types"] ?: @"",
              [hostContext[@"available"] boolValue],
              [hostContext[@"value"] unsignedLongLongValue],
              hostContextExact);
    }
    @synchronized (self) {
        self.targetLayerMatchSampleCountV157 += 1;
        self.targetLayerMatchCandidateCountV157 += sceneLayers.count;
        self.targetLayerMatchInvocationCountV157 += invokedCount;
        self.targetLayerMatchTrueCountV157 += matchedCount;
        self.targetLayerMatchExceptionCountV157 += exceptionCount;
    }
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=scene-layer-target-match-v157 phase=%@ kind=summary transitionID=%@ generation=%lu contextId=%u generationCurrent=%d owner=%@ sourcePresenter=%@ target=%@ targetClass=%@ scene=%@ sceneTypes=%@ layerManager=%@ layerManagerClass=%@ layerManagerTypes=%@ layersClass=%@ layersTypes=%@ observedSceneLayerCount=%lu capturedSceneLayerCount=%lu contextIDExactCount=%lu matcherEligibleCount=%lu matchesLayerTypes=%@ matchesLayerInvocationCount=%lu matchesLayerTrueCount=%lu matcherExceptionCount=%lu presentationView=%@ presentationViewClass=%@ viewBounds=%@ presentationViewTypes=%@ hostCandidateCount=%lu hostContextExactCount=%lu activateInvoked=0 deactivateInvoked=0 ownerSetterInvoked=0 sceneMutationInvoked=0 frameMutationInvoked=0 hostRevealed=0 businessMutation=0",
          phase ?: @"",
          transitionID ?: @"",
          (unsigned long)generation,
          contextId,
          generationCurrent,
          ownerToken ?: @"",
          MFSceneOwnerHandoffRuntimeObjectToken(presenter),
          MFSceneOwnerHandoffRuntimeObjectToken(target),
          MFSceneOwnerHandoffRuntimeClassToken(target),
          MFSceneOwnerHandoffRuntimeObjectToken(scene),
          sceneTypes,
          MFSceneOwnerHandoffRuntimeObjectToken(layerManager),
          MFSceneOwnerHandoffRuntimeClassToken(layerManager),
          layerManagerTypes,
          MFSceneOwnerHandoffRuntimeClassToken(layers),
          layersTypes,
          (unsigned long)observedSceneLayerCount,
          (unsigned long)sceneLayers.count,
          (unsigned long)exactContextIDCount,
          (unsigned long)matcherEligibleCount,
          matchesLayerTypes,
          (unsigned long)invokedCount,
          (unsigned long)matchedCount,
          (unsigned long)exceptionCount,
          MFSceneOwnerHandoffRuntimeObjectToken(presentationView),
          MFSceneOwnerHandoffRuntimeClassToken(presentationView),
          MFSceneOwnerHandoffRectGetter(
              presentationView, @"bounds", NULL),
          presentationViewTypes,
          (unsigned long)hostLayers.count,
          (unsigned long)exactHostContextCount);
}

- (void)handleMainTransitionPrepareV162:(NSNotification *)notification {
    if (!self.preparationWorker) {
        for (MFSceneOwnerHandoffController *worker in self.preparationWorkers.allValues) {
#if !defined(MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY)
            if (![[MFSceneSurfaceHandoffRegistry sharedRegistry] hasPendingClaimForScene:worker.preparationScene]) continue;
#endif
            [worker handleMainTransitionPrepareV162:notification];
        }
        return;
    }

    NSDictionary<NSString *, id> *info = notification.userInfo ?: @{};
    NSString *transitionIdentifier =
        [info[@"transitionIdentifier"] isKindOfClass:NSString.class] ?
            info[@"transitionIdentifier"] : @"";
    BOOL exactHomePrepare = NSThread.isMainThread &&
        [info[@"observerInstalled"] boolValue] &&
        [info[@"exactEventClass"] boolValue] &&
        ![info[@"duplicateFields"] boolValue] &&
        [info[@"sourceMainThread"] boolValue] &&
        [info[@"type"] isEqualToString:@"MainTransition"] &&
        [info[@"phase"] isEqualToString:@"Prepare"] &&
        [info[@"fromEnvironmentMode"] isEqualToString:@"application"] &&
        [info[@"targetEnvironmentMode"] isEqualToString:@"home-screen"] &&
        transitionIdentifier.length > 0;
    if (!exactHomePrepare) {
        return;
    }
    NSUInteger generation = 0;
    uint32_t contextId = 0;
    BOOL admitted = NO;
    @synchronized (self) {
        generation = self.retainedLayerPresenterGenerationV154;
        contextId = self.retainedLayerPresenterContextIdV154;
        admitted = generation > 0 && contextId > 0 &&
            self.retainedLayerTargetV153 != nil &&
            self.retainedLayerPresenterV154 != nil &&
            !(self.targetLayerMatchScheduledGenerationV157 == generation &&
              [self.targetLayerMatchTransitionIdentifierV157
                  isEqualToString:transitionIdentifier]);
        if (admitted) {
            self.targetLayerMatchScheduledGenerationV157 = generation;
            self.targetLayerMatchTransitionIdentifierV157 =
                transitionIdentifier;
        }
    }
    if (!admitted) {
        return;
    }
    id sourceOwner = nil;
    id sourcePresenter = nil;
    NSUInteger sourceSequence = 0;
    BOOL uniqueSourceOwner = [self resolveSourceOwnerV157:&sourceOwner
                                                 presenter:&sourcePresenter
                                                  sequence:&sourceSequence];
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=scene-layer-target-match-v157 phase=prepare-admission kind=summary transitionID=%@ generation=%lu contextId=%u uniqueSourceOwner=%d sourceSequence=%lu sourceOwner=%@ sourcePresenter=%@ sourceMainThread=1 readOnly=1 activateInvoked=0 deactivateInvoked=0 ownerSetterInvoked=0 businessMutation=0",
          transitionIdentifier,
          (unsigned long)generation,
          contextId,
          uniqueSourceOwner,
          (unsigned long)sourceSequence,
          MFSceneOwnerHandoffRuntimeObjectToken(sourceOwner),
          MFSceneOwnerHandoffRuntimeObjectToken(sourcePresenter));
    if (uniqueSourceOwner) {
        [self recordSceneLayerTargetMatchV157ForPresenter:sourcePresenter
                                              phase:@"prepare-sync"
                                       transitionID:transitionIdentifier
                                         generation:generation
                                          contextId:contextId
                                         ownerToken:
            MFSceneOwnerHandoffRuntimeObjectToken(sourceOwner)];
    }
    __weak typeof(self) weakSelf = self;
    for (NSNumber *delayValue in @[@0.0, @0.01, @0.025, @0.05,
                                    @0.10, @0.25]) {
        NSTimeInterval delay = delayValue.doubleValue;
        NSString *phase = delay <= 0.0 ? @"prepare-next-turn" :
            [NSString stringWithFormat:@"prepare+%.3f", delay];
        void (^sample)(void) = ^{
            MFSceneOwnerHandoffController *strongSelf = weakSelf;
            if (strongSelf == nil) {
                return;
            }
            id owner = nil;
            id presenter = nil;
            NSUInteger sequence = 0;
            BOOL unique = [strongSelf resolveSourceOwnerV157:&owner
                                                    presenter:&presenter
                                                     sequence:&sequence];
            if (!unique) {
                MFVerboseLog(@"[MeiFlow] small-window evidence stage=scene-layer-target-match-v157 phase=%@ kind=summary transitionID=%@ generation=%lu contextId=%u uniqueSourceOwner=0 sourceSequence=%lu capturedSceneLayerCount=0 matchesLayerInvocationCount=0 matchesLayerTrueCount=0 activateInvoked=0 deactivateInvoked=0 ownerSetterInvoked=0 businessMutation=0",
                      phase,
                      transitionIdentifier,
                      (unsigned long)generation,
                      contextId,
                      (unsigned long)sequence);
                return;
            }
            [strongSelf recordSceneLayerTargetMatchV157ForPresenter:presenter
                                                         phase:phase
                                                  transitionID:
                transitionIdentifier
                                                    generation:generation
                                                     contextId:contextId
                                                    ownerToken:
                MFSceneOwnerHandoffRuntimeObjectToken(owner)];
            if (delay <= 0.0) {
                [strongSelf attemptActiveOwnerHandoffV162ForTransitionID:
                    transitionIdentifier
                                                          generation:generation
                                                           contextId:contextId];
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

- (void)capturePreSetterSceneLayerMatchV157ForPresenter:(id)presenter
                                              ownerToken:(NSString *)ownerToken {
    if (!self.preparationWorker) {
        id scene = MFSceneOwnerHandoffObjectGetter(presenter, @"scene", NULL);
        [[self preparationWorkerForScene:scene create:NO]
            capturePreSetterSceneLayerMatchV157ForPresenter:presenter ownerToken:ownerToken];
        return;
    }

    NSUInteger generation = 0;
    uint32_t contextId = 0;
    NSString *transitionIdentifier = @"";
    @synchronized (self) {
        generation = self.retainedLayerPresenterGenerationV154;
        contextId = self.retainedLayerPresenterContextIdV154;
        transitionIdentifier =
            self.targetLayerMatchTransitionIdentifierV157 ?: @"";
    }
    if (generation == 0 || contextId == 0 || presenter == nil) {
        return;
    }
    [self recordSceneLayerTargetMatchV157ForPresenter:presenter
                                          phase:@"owner-release-pre"
                                   transitionID:transitionIdentifier
                                     generation:generation
                                      contextId:contextId
                                     ownerToken:ownerToken ?: @""];
}

- (void)attemptActiveOwnerHandoffV162ForTransitionID:(NSString *)transitionID
                                          generation:(NSUInteger)generation
                                           contextId:(uint32_t)contextId {
    NSAssert(NSThread.isMainThread,
             @"Active owner handoff must run on the main thread");
    id earlyTarget = nil;
    id earlyPresenter = nil;
    uint32_t earlyContextId = contextId;
    NSString *sourcePresenterToken = @"";
    NSString *sourceSceneToken = @"";
    BOOL stateCurrent = NO;
    @synchronized (self) {
        stateCurrent = generation > 0 && contextId > 0 &&
            self.retainedLayerTargetV153 != nil &&
            self.retainedLayerPresenterV154 != nil &&
            self.retainedLayerPresenterGenerationV154 == generation &&
            self.retainedLayerPresenterContextIdV154 == contextId &&
            self.activeOwnerAttemptedGenerationV162 != generation &&
            !self.activeOwnerActivateInvokedV162 &&
            !self.activeSceneProtectionActiveV162 &&
            [self.targetLayerMatchTransitionIdentifierV157
                isEqualToString:transitionID ?: @""];
        earlyTarget = stateCurrent ? self.retainedLayerTargetV153 : nil;
        earlyPresenter = stateCurrent ?
            self.retainedLayerPresenterV154 : nil;
        sourcePresenterToken =
            self.retainedLayerTargetPresenterTokenV153 ?: @"";
        sourceSceneToken = self.retainedLayerTargetSceneTokenV153 ?: @"";
    }
    id sourceOwner = nil;
    id sourcePresenter = nil;
    NSUInteger sourceSequence = 0;
    BOOL uniqueSourceOwner = stateCurrent &&
        [self resolveSourceOwnerV157:&sourceOwner
                            presenter:&sourcePresenter
                             sequence:&sourceSequence];
    NSString *sourceSceneTypes = @"";
    id sourceScene = MFSceneOwnerHandoffObjectGetter(
        sourcePresenter, @"scene", &sourceSceneTypes
    );
#if !defined(MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY)
    BOOL handoffConsumerWaiting =
        [[MFSceneSurfaceHandoffRegistry sharedRegistry]
            hasPendingClaimForScene:sourceScene];
    if (!handoffConsumerWaiting) {
        NSLog(@"[MeiFlow] small-window handoff stage=prepare-rejected-v163 transitionID=%@ generation=%lu scene=%@ reason=no-exact-scene-consumer ownerMutation=0 executionLease=0 shellAttached=0",
              transitionID ?: @"",
              (unsigned long)generation,
              MFSceneOwnerHandoffRuntimeObjectToken(sourceScene));
        return;
    }
#endif
    NSString *layerManagerTypes = @"";
    id layerManager = MFSceneOwnerHandoffObjectGetter(
        sourceScene, @"layerManager", &layerManagerTypes
    );
    NSString *layersTypes = @"";
    id layers = MFSceneOwnerHandoffObjectGetter(
        layerManager, @"layers", &layersTypes
    );
    NSUInteger observedLayerCount = 0;
    NSMutableArray *eligibleLayers = [NSMutableArray array];
    NSMutableArray<NSNumber *> *eligibleContextIDs =
        [NSMutableArray array];
    NSUInteger earlyMatcherInvocationCount = 0;
    NSUInteger earlyMatcherTrueCount = 0;
    NSUInteger earlyMatcherExceptionCount = 0;
    id earlyMatchedLayer = nil;
    if ([layers conformsToProtocol:@protocol(NSFastEnumeration)]) {
        for (id layer in layers) {
            if (observedLayerCount >= 16) {
                break;
            }
            observedLayerCount += 1;
            NSDictionary<NSString *, id> *contextIDEvidence =
                MFSceneOwnerHandoffIntegerGetterEvidenceV152(
                    layer, @"contextID"
                );
            BOOL eligible =
                [contextIDEvidence[@"available"] boolValue] &&
                [contextIDEvidence[@"types"]
                    isEqualToString:@"I16@0:8"] &&
                [contextIDEvidence[@"value"] unsignedIntValue] > 0;
            if (!eligible) {
                continue;
            }
            [eligibleLayers addObject:layer];
            [eligibleContextIDs addObject:@(
                [contextIDEvidence[@"value"] unsignedIntValue])];
            NSString *types = @"";
            BOOL invoked = NO;
            NSString *exceptionName = @"";
            NSString *exceptionReason = @"";
            BOOL matched = MFSceneOwnerHandoffMatchLayerTargetV157(
                earlyTarget,
                layer,
                &types,
                &invoked,
                &exceptionName,
                &exceptionReason
            );
            if (invoked) {
                earlyMatcherInvocationCount += 1;
            }
            if (matched) {
                earlyMatcherTrueCount += 1;
                earlyMatchedLayer = layer;
            }
            if (exceptionName.length > 0) {
                earlyMatcherExceptionCount += 1;
            }
        }
    }

    NSUInteger eligibleLayerCount = eligibleLayers.count;
    id currentLayer = nil;
    uint32_t currentContextId = 0;
    NSString *selectedBy = @"none";
    if (earlyMatcherExceptionCount == 0 &&
        earlyMatcherInvocationCount == eligibleLayerCount &&
        earlyMatcherTrueCount == 1 && earlyMatchedLayer != nil) {
        currentLayer = earlyMatchedLayer;
        NSUInteger selectedIndex = [eligibleLayers indexOfObjectIdenticalTo:
            currentLayer];
        if (selectedIndex != NSNotFound &&
            selectedIndex < eligibleContextIDs.count) {
            currentContextId =
                eligibleContextIDs[selectedIndex].unsignedIntValue;
            selectedBy = @"early-target-match";
        }
    } else if (earlyMatcherExceptionCount == 0 &&
               earlyMatcherTrueCount == 0 &&
               earlyMatcherInvocationCount == eligibleLayerCount &&
               eligibleLayerCount == 1) {
        currentLayer = eligibleLayers.firstObject;
        currentContextId = eligibleContextIDs.firstObject.unsignedIntValue;
        selectedBy = @"single-current-layer";
    }
    uint32_t nativeRepresentativeContextID = 0;
    NSDictionary *nativeLayerSet = nil;
    id nativeSourceTarget = MFSceneOwnerHandoffNativeLayerTarget(sourcePresenter, sourceScene,
        &nativeRepresentativeContextID, &nativeLayerSet);
    if (nativeSourceTarget != nil) {
        NSUInteger index = [eligibleContextIDs indexOfObject:@(nativeRepresentativeContextID)];
        currentLayer = index == NSNotFound ? nil : eligibleLayers[index];
        currentContextId = currentLayer == nil ? 0 : nativeRepresentativeContextID;
        selectedBy = @"native-source-layer-set";
    }
    BOOL wholeSceneSelection = NO;
    NSDictionary *wholeSceneDetails = nil;
    if (nativeSourceTarget == nil &&
        [nativeLayerSet[@"sourceHostCount"] unsignedIntegerValue] > 1) {
        // Diagnostics only (device, 395): when host and Scene sets do match, the
        // whole-Scene presenter (356) activates but never receives an owner
        // assignment on iOS 17.1.1 (owner-assignment-timeout, then rollback), so a
        // multi-layer App always takes the primary-layer path below.
        (void)MFSceneOwnerHandoffWholeSceneContextIDsV356(
            sourcePresenter, sourceScene, &wholeSceneDetails);
    }
    NSDictionary *primaryLayerDetails = nil;
    // Layers without a positive contextID (WeChat's remote keyboard window while
    // the keyboard is up: 3 observed, 2 eligible) are not hostable App layers and
    // do not disqualify the eligible ones; only a truncated enumeration does.
    if (nativeSourceTarget == nil && !wholeSceneSelection && currentLayer == nil &&
        eligibleLayerCount >= 2 && earlyMatcherExceptionCount == 0 &&
        observedLayerCount < 16 &&
        [NSSet setWithArray:eligibleContextIDs].count == eligibleLayerCount) {
        // iOS 17.1.1 (device, 392/393): an App re-creates its window contexts
        // between foreground sessions, so the early target rarely matches, and
        // the system host's context matches a Scene layer only within the same
        // session (Settings: host 7620524 against layers {3179617845,
        // 3825611416}). A multi-layer App (Settings always; WeChat once its
        // keyboard window exists) therefore failed every shrink until relaunch,
        // and the whole-Scene presenter (356) activates without ever receiving
        // an owner assignment. Pick the App's base layer for the proven
        // per-layer presenter: the layer the live host shows if any, else the
        // lowest window level (the main window), else the first layer.
        id sourcePresentationViewForHosts = MFSceneOwnerHandoffObjectGetter(
            sourcePresenter, @"presentationView", NULL);
        NSMutableArray<NSNumber *> *liveHostContextIDs = [NSMutableArray array];
        for (id host in MFSceneOwnerHandoffLayerHostCandidatesV157(sourcePresentationViewForHosts)) {
            NSDictionary *evidence = MFSceneOwnerHandoffIntegerGetterEvidenceV152(host, @"contextId");
            if ([evidence[@"available"] boolValue] && [evidence[@"types"] isEqual:@"I16@0:8"] &&
                [evidence[@"value"] unsignedIntValue] > 0) {
                [liveHostContextIDs addObject:@([evidence[@"value"] unsignedIntValue])];
            }
        }
        NSUInteger selectedIndex = NSNotFound;
        NSString *primaryReason = @"";
        for (NSNumber *hostContextID in liveHostContextIDs) {
            NSUInteger index = [eligibleContextIDs indexOfObject:hostContextID];
            if (index != NSNotFound) {
                selectedIndex = index;
                primaryReason = @"live-host-layer";
                break;
            }
        }
        NSMutableArray<NSNumber *> *levels = [NSMutableArray array];
        if (selectedIndex == NSNotFound) {
            BOOL levelsComplete = YES;
            double lowestLevel = 0.0;
            for (NSUInteger index = 0; index < eligibleLayers.count; index++) {
                BOOL levelAvailable = NO;
                double level = MFSceneOwnerHandoffDoubleGetterV393(
                    eligibleLayers[index], @"level", &levelAvailable);
                if (!levelAvailable) { levelsComplete = NO; break; }
                [levels addObject:@(level)];
                if (selectedIndex == NSNotFound || level < lowestLevel) {
                    selectedIndex = index;
                    lowestLevel = level;
                }
            }
            if (!levelsComplete) {
                selectedIndex = 0;
                primaryReason = @"first-layer";
            } else {
                primaryReason = @"lowest-level-layer";
            }
        }
        currentLayer = eligibleLayers[selectedIndex];
        currentContextId = eligibleContextIDs[selectedIndex].unsignedIntValue;
        selectedBy = [@"primary-layer-v393:" stringByAppendingString:primaryReason];
        primaryLayerDetails = @{@"selectedIndex": @(selectedIndex), @"layerCount": @(eligibleLayerCount),
                                @"ineligibleLayerCount": @(observedLayerCount - eligibleLayerCount),
                                @"liveHostContextCount": @(liveHostContextIDs.count),
                                @"liveHostMatchesLayer": @([primaryReason isEqualToString:@"live-host-layer"]),
                                @"levels": [levels copy]};
    }
    if (currentLayer == nil && nativeSourceTarget == nil && !wholeSceneSelection &&
        [selectedBy isEqualToString:@"none"]) {
        // Nothing can be published for this source; let the consumer fail fast
        // (355) instead of holding the user for the 3 s waiter timeout.
        selectedBy = @"layer-set-unverified";
        @synchronized (self) {
            self.seedRejectedSceneTokenV355 = sourceSceneToken;
        }
    }
    NSLog(@"[MeiFlow] small-window handoff stage=native-layer-set-selection scene=%@ selectedBy=%@ details=%@ wholeScene=%@ primaryLayer=%@",
        MFSceneOwnerHandoffRuntimeObjectToken(sourceScene), selectedBy, nativeLayerSet, wholeSceneDetails, primaryLayerDetails);
    BOOL contextGenerationChanged = currentContextId > 0 &&
        currentContextId != earlyContextId;

    NSString *factoryClass = @"";
    NSString *factoryTypes = @"";
    NSString *targetExceptionName = @"";
    NSString *targetExceptionReason = @"";
    id freshTarget = currentLayer != nil && currentContextId > 0 ?
        (nativeSourceTarget ?: MFSceneOwnerHandoffCreateRetainedLayerTargetV153(
            currentContextId,
            &factoryClass,
            &factoryTypes,
            &targetExceptionName,
            &targetExceptionReason
        )) : nil;
    NSUInteger freshMatcherInvocationCount = 0;
    NSUInteger freshMatcherTrueCount = 0;
    NSUInteger freshMatcherExceptionCount = 0;
    id freshMatchedLayer = nil;
    NSMutableSet<NSNumber *> *freshMatchedContextIDs = [NSMutableSet set];
    for (id layer in eligibleLayers) {
        NSString *types = @"";
        BOOL invoked = NO;
        NSString *exceptionName = @"";
        NSString *exceptionReason = @"";
        BOOL matched = MFSceneOwnerHandoffMatchLayerTargetV157(
            freshTarget,
            layer,
            &types,
            &invoked,
            &exceptionName,
            &exceptionReason
        );
        if (invoked) freshMatcherInvocationCount += 1;
        if (matched) {
            freshMatcherTrueCount += 1;
            freshMatchedLayer = layer;
            NSUInteger index = [eligibleLayers indexOfObjectIdenticalTo:layer];
            if (index != NSNotFound) [freshMatchedContextIDs addObject:eligibleContextIDs[index]];
        }
        if (exceptionName.length > 0) {
            freshMatcherExceptionCount += 1;
        }
    }
    NSSet *nativeSourceIDs = [NSSet setWithArray:nativeLayerSet[@"sourceContextIDs"] ?: @[]];
    BOOL exactLayerSelection = nativeSourceTarget != nil ?
        (nativeSourceIDs.count > 0 && freshMatcherTrueCount == nativeSourceIDs.count &&
         [freshMatchedContextIDs isEqualToSet:nativeSourceIDs]) :
        (freshMatcherTrueCount == 1 && freshMatchedLayer == currentLayer);
    BOOL freshTargetExact = freshTarget != nil && currentLayer != nil &&
        eligibleLayerCount > 0 &&
        freshMatcherInvocationCount == eligibleLayerCount &&
        exactLayerSelection &&
        freshMatcherExceptionCount == 0 &&
        (nativeSourceTarget != nil || freshMatchedLayer == currentLayer);

    NSString *presentationManagerTypes = @"";
    id presentationManager = MFSceneOwnerHandoffObjectGetter(
        sourceScene, @"uiPresentationManager", &presentationManagerTypes
    );
    NSString *managerSceneTypes = @"";
    id managerScene = MFSceneOwnerHandoffObjectGetter(
        presentationManager, @"scene", &managerSceneTypes
    );
    NSString *earlyIdentifierTypes = @"";
    id earlyIdentifierValue = MFSceneOwnerHandoffObjectGetter(
        earlyPresenter, @"identifier", &earlyIdentifierTypes);
    NSString *earlyIdentifier =
        [earlyIdentifierValue isKindOfClass:NSString.class] ?
            earlyIdentifierValue : @"";
    NSString *freshIdentifier = [NSString stringWithFormat:
        @"meiflow-pre-release-layer-prepare-%u-%lu",
        currentContextId, (unsigned long)generation];
    BOOL freshIdentifierCanonical = [freshIdentifier
        hasPrefix:@"meiflow-pre-release-layer-"];
    BOOL freshIdentifierDistinct =
        [earlyIdentifierTypes isEqualToString:@"@16@0:8"] &&
        earlyIdentifier.length > 0 &&
        ![freshIdentifier isEqualToString:earlyIdentifier];
    NSString *managerClass = @"";
    NSString *createTypes = @"";
    BOOL createInvoked = NO;
    NSString *presenterExceptionName = @"";
    NSString *presenterExceptionReason = @"";
    BOOL presenterCreationAdmitted = freshTargetExact && managerScene == sourceScene &&
        freshIdentifierCanonical && freshIdentifierDistinct;
    if (presenterCreationAdmitted && wholeSceneSelection) {
        managerClass = MFSceneOwnerHandoffRuntimeClassToken(presentationManager);
    }
    id freshPresenter = presenterCreationAdmitted && wholeSceneSelection ?
        MFSceneOwnerHandoffCreateWholeScenePresenterV356(
            presentationManager, freshIdentifier, &createTypes, &createInvoked,
            &presenterExceptionName, &presenterExceptionReason) :
        presenterCreationAdmitted ?
        MFSceneOwnerHandoffCreateInactiveLayerPresenterV154(
            presentationManager,
            freshTarget,
            freshIdentifier,
            &managerClass,
            &createTypes,
            &createInvoked,
            &presenterExceptionName,
            &presenterExceptionReason
        ) : nil;
    @synchronized (self) {
        if (currentLayer != nil && currentContextId > 0 && nativeSourceTarget == nil) {
            self.layerTargetFactoryInvocationCountV153 += 1;
        }
        if (freshTarget != nil && nativeSourceTarget == nil) {
            self.layerTargetFactorySuccessCountV153 += 1;
        }
        if (createInvoked) {
            self.layerPresenterCreateCountV154 += 1;
        }
        if (freshPresenter != nil) {
            self.layerPresenterCreateSuccessCountV154 += 1;
        }
    }
    NSString *freshSceneTypes = @"";
    id freshScene = MFSceneOwnerHandoffObjectGetter(
        freshPresenter, @"scene", &freshSceneTypes);
    NSString *sourcePresentationViewTypes = @"";
    id sourcePresentationView = MFSceneOwnerHandoffObjectGetter(
        sourcePresenter, @"presentationView",
        &sourcePresentationViewTypes
    );
    NSArray *sourceHosts =
        MFSceneOwnerHandoffLayerHostCandidatesV157(
            sourcePresentationView);
    NSString *freshPresentationViewTypes = @"";
    id freshPresentationView = MFSceneOwnerHandoffObjectGetter(
        freshPresenter, @"presentationView",
        &freshPresentationViewTypes
    );
    CGRect sourceBounds = MFSceneOwnerHandoffRectFromStringV153(
        MFSceneOwnerHandoffRectGetter(
            sourcePresentationView, @"bounds", NULL)
    );
    CGRect freshBounds = MFSceneOwnerHandoffRectFromStringV153(
        MFSceneOwnerHandoffRectGetter(
            freshPresentationView, @"bounds", NULL)
    );
    CGFloat widthDelta = sourceBounds.size.width - freshBounds.size.width;
    CGFloat heightDelta = sourceBounds.size.height - freshBounds.size.height;
    if (widthDelta < 0.0) widthDelta = -widthDelta;
    if (heightDelta < 0.0) heightDelta = -heightDelta;
    // Handoff preserves the native source geometry in either orientation.
    // Scene identity, unique layer evidence and lifecycle ABI remain separate gates.
    BOOL sameNativeBounds =
        isfinite(sourceBounds.size.width) && isfinite(sourceBounds.size.height) &&
        isfinite(freshBounds.size.width) && isfinite(freshBounds.size.height) &&
        sourceBounds.size.width > 0.0 && sourceBounds.size.height > 0.0 &&
        freshBounds.size.width > 0.0 && freshBounds.size.height > 0.0 &&
        widthDelta <= 0.5 && heightDelta <= 0.5;
    NSString *activateTypes = MFSceneOwnerHandoffRuntimeMethodTypes(
        class_getInstanceMethod(
            [freshPresenter class], sel_registerName("activate")));
    NSString *deactivateTypes = MFSceneOwnerHandoffRuntimeMethodTypes(
        class_getInstanceMethod(
            [freshPresenter class], sel_registerName("deactivate")));
    NSString *invalidateTypes = MFSceneOwnerHandoffRuntimeMethodTypes(
        class_getInstanceMethod(
            [freshPresenter class], sel_registerName("invalidate")));
    NSTimeInterval remaining =
        MFSceneOwnerHandoffInactivePresenterRetentionSecondsV154;
    BOOL exactIdentity = uniqueSourceOwner && sourceSequence > 0 &&
        [MFSceneOwnerHandoffRuntimeObjectToken(sourcePresenter)
            isEqualToString:sourcePresenterToken] &&
        sourceScene != nil && sourceScene == freshScene &&
        [MFSceneOwnerHandoffRuntimeObjectToken(sourceScene)
            isEqualToString:sourceSceneToken] &&
        [sourceSceneTypes isEqualToString:@"@16@0:8"] &&
        [freshSceneTypes isEqualToString:@"@16@0:8"] &&
        [presentationManagerTypes isEqualToString:@"@16@0:8"] &&
        [managerSceneTypes isEqualToString:@"@16@0:8"];
    BOOL uniqueSceneLayerTarget = freshTargetExact;
    BOOL presentationReady = sourcePresentationView != nil &&
        freshPresentationView != nil && sourceHosts.count > 0 &&
        [sourcePresentationViewTypes isEqualToString:@"@16@0:8"] &&
        [freshPresentationViewTypes isEqualToString:@"@16@0:8"] &&
        sameNativeBounds;
    BOOL lifecycleABIExact =
        [activateTypes isEqualToString:@"v16@0:8"] &&
        [deactivateTypes isEqualToString:@"v16@0:8"] &&
        [invalidateTypes isEqualToString:@"v16@0:8"];
    BOOL gatePassed = stateCurrent && currentContextId > 0 &&
        currentLayer != nil && exactIdentity &&
        freshIdentifierCanonical && freshIdentifierDistinct &&
        uniqueSceneLayerTarget && presentationReady &&
        lifecycleABIExact && remaining >= 12.0;
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=prepare-time-target-v162 phase=create-and-verify transitionID=%@ earlyGeneration=%lu earlyContextId=%u currentContextId=%u contextGenerationChanged=%d selectedBy=%@ observedLayerCount=%lu eligibleLayerCount=%lu earlyMatcherInvocationCount=%lu earlyMatcherTrueCount=%lu earlyMatcherExceptionCount=%lu currentLayer=%@ factoryClass=%@ factoryTypes=%@ freshTarget=%@ freshMatcherInvocationCount=%lu freshMatcherTrueCount=%lu freshMatcherExceptionCount=%lu freshMatchedLayer=%@ freshTargetExact=%d earlyIdentifier=%@ earlyIdentifierTypes=%@ freshIdentifier=%@ freshIdentifierCanonical=%d freshIdentifierDistinct=%d managerClass=%@ managerGetterTypes=%@ managerSceneTypes=%@ createTypes=%@ createInvoked=%d freshPresenter=%@ freshScene=%@ sourceScene=%@ sourceHostCount=%lu sourceBounds=%.0fx%.0f freshBounds=%.0fx%.0f sameNativeBounds=%d activateTypes=%@ deactivateTypes=%@ invalidateTypes=%@ remainingSeconds=%.3f gatePassed=%d targetExceptionName=%@ targetExceptionReason=%@ presenterExceptionName=%@ presenterExceptionReason=%@ nativeSourceTargetRevalidated=%d wholeSceneSelection=%d earlyTargetActivated=0 FBUpdateSceneTransactionInvoked=0 shellAttached=0 hostRevealed=0",
          transitionID ?: @"",
          (unsigned long)generation,
          earlyContextId,
          currentContextId,
          contextGenerationChanged,
          selectedBy,
          (unsigned long)observedLayerCount,
          (unsigned long)eligibleLayerCount,
          (unsigned long)earlyMatcherInvocationCount,
          (unsigned long)earlyMatcherTrueCount,
          (unsigned long)earlyMatcherExceptionCount,
          MFSceneOwnerHandoffRuntimeObjectToken(currentLayer),
          factoryClass,
          factoryTypes,
          MFSceneOwnerHandoffRuntimeObjectToken(freshTarget),
          (unsigned long)freshMatcherInvocationCount,
          (unsigned long)freshMatcherTrueCount,
          (unsigned long)freshMatcherExceptionCount,
          MFSceneOwnerHandoffRuntimeObjectToken(freshMatchedLayer),
          freshTargetExact,
          earlyIdentifier,
          earlyIdentifierTypes,
          freshIdentifier,
          freshIdentifierCanonical,
          freshIdentifierDistinct,
          managerClass,
          presentationManagerTypes,
          managerSceneTypes,
          createTypes,
          createInvoked,
          MFSceneOwnerHandoffRuntimeObjectToken(freshPresenter),
          MFSceneOwnerHandoffRuntimeObjectToken(freshScene),
          MFSceneOwnerHandoffRuntimeObjectToken(sourceScene),
          (unsigned long)sourceHosts.count,
          sourceBounds.size.width,
          sourceBounds.size.height,
          freshBounds.size.width,
          freshBounds.size.height,
          sameNativeBounds,
          activateTypes,
          deactivateTypes,
          invalidateTypes,
          remaining,
          gatePassed,
          targetExceptionName,
          targetExceptionReason,
          presenterExceptionName,
          presenterExceptionReason,
          nativeSourceTarget != nil, wholeSceneSelection);
    if (!gatePassed) {
        if (freshPresenter != nil) {
            BOOL invalidated =
                MFSceneOwnerHandoffInvalidateInactivePresenterV154(
                freshPresenter, NULL, NULL, NULL, NULL);
            @synchronized (self) {
                if (invalidated) {
                    self.layerPresenterInvalidateCountV154 += 1;
                } else {
                    self.layerPresenterInvalidateFailureCountV154 += 1;
                }
            }
        }
        return;
    }

    id replacedTarget = nil;
    id replacedPresenter = nil;
    NSUInteger freshGeneration = 0;
    BOOL freshTargetInstalled = NO;
    @synchronized (self) {
        freshTargetInstalled =
            self.retainedLayerTargetV153 == earlyTarget &&
            self.retainedLayerPresenterV154 == earlyPresenter &&
            self.retainedLayerPresenterGenerationV154 == generation &&
            self.retainedLayerPresenterContextIdV154 == earlyContextId &&
            self.activeOwnerAttemptedGenerationV162 != generation;
        if (freshTargetInstalled) {
            replacedTarget = self.retainedLayerTargetV153;
            replacedPresenter = self.retainedLayerPresenterV154;
            self.retainedLayerTargetGenerationV153 += 1;
            freshGeneration = self.retainedLayerTargetGenerationV153;
            self.retainedLayerTargetV153 = freshTarget;
            self.retainedLayerTargetContextIdV153 = currentContextId;
            self.retainedLayerTargetSceneTokenV153 = sourceSceneToken;
            self.retainedLayerTargetPresenterTokenV153 =
                sourcePresenterToken;
            self.retainedLayerPresenterV154 = freshPresenter;
            self.retainedLayerPresenterIdentifierV154 = freshIdentifier;
            self.retainedLayerPresenterContextIdV154 = currentContextId;
            self.retainedLayerPresenterGenerationV154 = freshGeneration;
            self.retainedLayerPresenterCreatedAtV154 = [NSDate date];
            self.targetLayerMatchScheduledGenerationV157 = freshGeneration;
            self.targetLayerMatchTransitionIdentifierV157 =
                transitionID ?: @"";
            self.layerTargetReleaseCountV153 +=
                replacedTarget == nil ? 0 : 1;
            self.activeOwnerAttemptedGenerationV162 = freshGeneration;
            self.activeOwnerPendingGenerationV162 = freshGeneration;
            self.activeOwnerActivateInvokedV162 = NO;
            self.activeOwnerActivateSucceededV162 = NO;
            self.activeOwnerCurrentV162 = NO;
            self.activeOwnerCleanupStartedV162 = NO;
            self.activeOwnerSourceOwnerV162 = sourceOwner;
            self.activeOwnerSourceOwnerTokenV162 =
                MFSceneOwnerHandoffRuntimeObjectToken(sourceOwner);
            self.activeOwnerSourceReleasedV162 = NO;
            self.activeOwnerTokenV162 = @"";
            self.activeOwnerTransitionIdentifierV162 = transitionID ?: @"";
            self.activeSceneProtectionLeaseTokenV162 = @"";
            self.activeSceneProtectionActiveV162 = NO;
        }
    }
    if (!freshTargetInstalled) {
        BOOL invalidated =
            MFSceneOwnerHandoffInvalidateInactivePresenterV154(
            freshPresenter, NULL, NULL, NULL, NULL);
        @synchronized (self) {
            if (invalidated) {
                self.layerPresenterInvalidateCountV154 += 1;
            } else {
                self.layerPresenterInvalidateFailureCountV154 += 1;
            }
        }
        return;
    }
    NSString *oldInvalidateTypes = @"";
    BOOL oldInvalidateInvoked = NO;
    NSString *oldInvalidateExceptionName = @"";
    NSString *oldInvalidateExceptionReason = @"";
    BOOL earlyPresenterInvalidated = replacedPresenter == nil ||
        MFSceneOwnerHandoffInvalidateInactivePresenterV154(
            replacedPresenter,
            &oldInvalidateTypes,
            &oldInvalidateInvoked,
            &oldInvalidateExceptionName,
            &oldInvalidateExceptionReason
        );
    if (replacedPresenter != nil) {
        @synchronized (self) {
            if (earlyPresenterInvalidated) {
                self.layerPresenterInvalidateCountV154 += 1;
            } else {
                self.layerPresenterInvalidateFailureCountV154 += 1;
            }
        }
    }
    generation = freshGeneration;
    contextId = currentContextId;
    id retainedPresenter = freshPresenter;
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=prepare-time-target-v162 phase=installed transitionID=%@ generation=%lu earlyContextId=%u currentContextId=%u contextGenerationChanged=%d selectedBy=%@ replacedTarget=%@ freshTarget=%@ replacedPresenter=%@ freshPresenter=%@ freshTargetInstalled=1 earlyPresenterInvalidated=%d oldInvalidateTypes=%@ oldInvalidateInvoked=%d oldInvalidateExceptionName=%@ oldInvalidateExceptionReason=%@ earlyTargetActivated=0 activeAuthority=prepare-time-fresh-only",
          transitionID ?: @"",
          (unsigned long)generation,
          earlyContextId,
          currentContextId,
          contextGenerationChanged,
          selectedBy,
          MFSceneOwnerHandoffRuntimeObjectToken(replacedTarget),
          MFSceneOwnerHandoffRuntimeObjectToken(freshTarget),
          MFSceneOwnerHandoffRuntimeObjectToken(replacedPresenter),
          MFSceneOwnerHandoffRuntimeObjectToken(freshPresenter),
          earlyPresenterInvalidated,
          oldInvalidateTypes,
          oldInvalidateInvoked,
          oldInvalidateExceptionName,
          oldInvalidateExceptionReason);
    MFOpenTimelineMark(@"owner-gate");
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=active-owner-handoff-v162 phase=gate transitionID=%@ generation=%lu contextId=%u stateCurrent=1 uniqueSourceOwner=%d sourceSequence=%lu sourceOwner=%@ sourcePresenter=%@ retainedPresenter=%@ sourceScene=%@ retainedScene=%@ exactIdentity=%d layerManager=%@ layerManagerTypes=%@ layersClass=%@ layersTypes=%@ observedLayerCount=%lu eligibleLayerCount=%lu freshMatcherTrueCount=%lu freshMatcherExceptionCount=%lu currentLayer=%@ freshMatchedLayer=%@ uniqueSceneLayerTarget=%d sourceHostCount=%lu sourceBounds=%.0fx%.0f retainedBounds=%.0fx%.0f sameNativeBounds=%d activateTypes=%@ deactivateTypes=%@ invalidateTypes=%@ remainingSeconds=%.3f gatePassed=1 modifyPresentationContextInvoked=0 sceneMutationInvoked=0 frameMutationInvoked=0 hostRevealed=0 businessMutation=prepare-time-fresh-target-install-only",
          transitionID ?: @"",
          (unsigned long)generation,
          contextId,
          uniqueSourceOwner,
          (unsigned long)sourceSequence,
          MFSceneOwnerHandoffRuntimeObjectToken(sourceOwner),
          MFSceneOwnerHandoffRuntimeObjectToken(sourcePresenter),
          MFSceneOwnerHandoffRuntimeObjectToken(retainedPresenter),
          MFSceneOwnerHandoffRuntimeObjectToken(sourceScene),
          MFSceneOwnerHandoffRuntimeObjectToken(freshScene),
          exactIdentity,
          MFSceneOwnerHandoffRuntimeObjectToken(layerManager),
          layerManagerTypes,
          MFSceneOwnerHandoffRuntimeClassToken(layers),
          layersTypes,
          (unsigned long)observedLayerCount,
          (unsigned long)eligibleLayerCount,
          (unsigned long)freshMatcherTrueCount,
          (unsigned long)freshMatcherExceptionCount,
          MFSceneOwnerHandoffRuntimeObjectToken(currentLayer),
          MFSceneOwnerHandoffRuntimeObjectToken(freshMatchedLayer),
          uniqueSceneLayerTarget,
          (unsigned long)sourceHosts.count,
          sourceBounds.size.width,
          sourceBounds.size.height,
          freshBounds.size.width,
          freshBounds.size.height,
          sameNativeBounds,
          activateTypes,
          deactivateTypes,
          invalidateTypes,
          remaining);

    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MFSceneOwnerHandoffInactivePresenterRetentionSecondsV154 *
                  NSEC_PER_SEC)
    ), dispatch_get_main_queue(), ^{
        BOOL current = NO;
        BOOL active = NO;
        @synchronized (self) {
            current = self.retainedLayerPresenterGenerationV154 ==
                    freshGeneration &&
                self.retainedLayerPresenterV154 == freshPresenter;
            active = current && self.activeOwnerActivateInvokedV162 &&
                !self.activeOwnerCleanupStartedV162;
        }
        if (!current) return;
        if (active) {
            [self cleanupActiveOwnerV162ForGeneration:freshGeneration
                                               reason:@"bounded-retention-expired"];
            return;
        }
        BOOL invalidated =
            MFSceneOwnerHandoffInvalidateInactivePresenterV154(
            freshPresenter, NULL, NULL, NULL, NULL);
        @synchronized (self) {
            if (self.retainedLayerPresenterGenerationV154 ==
                    freshGeneration &&
                self.retainedLayerPresenterV154 == freshPresenter) {
                if (invalidated) {
                    self.layerPresenterInvalidateCountV154 += 1;
                } else {
                    self.layerPresenterInvalidateFailureCountV154 += 1;
                }
                if (self.retainedLayerTargetV153 != nil) {
                    self.layerTargetReleaseCountV153 += 1;
                }
                self.retainedLayerPresenterV154 = nil;
                self.retainedLayerPresenterIdentifierV154 = @"";
                self.retainedLayerPresenterContextIdV154 = 0;
                self.retainedLayerPresenterGenerationV154 = 0;
                self.retainedLayerPresenterCreatedAtV154 = nil;
                self.retainedLayerTargetV153 = nil;
                self.retainedLayerTargetContextIdV153 = 0;
                self.retainedLayerTargetSceneTokenV153 = @"";
                self.retainedLayerTargetPresenterTokenV153 = @"";
            }
        }
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=prepare-time-target-v162 phase=bounded-cleanup generation=%lu contextId=%u freshPresenter=%@ freshTarget=%@ active=0 presenterRetained=0 targetRetained=0 businessMutation=bounded-cleanup-only",
              (unsigned long)freshGeneration,
              currentContextId,
              MFSceneOwnerHandoffRuntimeObjectToken(freshPresenter),
              MFSceneOwnerHandoffRuntimeObjectToken(freshTarget));
    });

    NSString *actualActivateTypes = @"";
    BOOL activateInvoked = NO;
    NSString *exceptionName = @"";
    NSString *exceptionReason = @"";
#if !defined(MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY)
    MFSceneSurfaceHandoffRegistry *receiverRegistry = [MFSceneSurfaceHandoffRegistry sharedRegistry];
    id inactiveView = MFSceneOwnerHandoffObjectGetter(retainedPresenter, @"presentationView", NULL);
    if (![receiverRegistry preparePresentationForScene:sourceScene presenter:retainedPresenter view:inactiveView]) {
        [self cleanupActiveOwnerV162ForGeneration:generation reason:@"receiver-mount-rejected-v353"];
        return;
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
#endif
    BOOL activateSucceeded = MFSceneOwnerHandoffSendVoidExactV162(
        retainedPresenter,
        "activate",
        &actualActivateTypes,
        &activateInvoked,
        &exceptionName,
        &exceptionReason
    );
    BOOL ownerAssignedSynchronously = NO;
    BOOL sceneProtectionActiveSynchronously = NO;
    @synchronized (self) {
        if (self.retainedLayerPresenterV154 == retainedPresenter &&
            self.retainedLayerPresenterGenerationV154 == generation) {
            self.activeOwnerActivateInvokedV162 = activateInvoked;
            self.activeOwnerActivateSucceededV162 = activateSucceeded;
            if (activateInvoked) {
                self.activeOwnerActivateInvocationCountV162 += 1;
            }
            if (activateSucceeded) {
                self.activeOwnerActivateSuccessCountV162 += 1;
            }
            self.activeOwnerPendingGenerationV162 = 0;
            ownerAssignedSynchronously = self.activeOwnerCurrentV162;
            sceneProtectionActiveSynchronously =
                self.activeSceneProtectionActiveV162;
        }
    }
#if !defined(MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY)
    @try {
        [receiverRegistry finishPreparedActivationForScene:sourceScene presenter:retainedPresenter
            succeeded:activateInvoked && activateSucceeded];
    } @finally { [CATransaction commit]; }
#endif
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=active-owner-handoff-v162 phase=activate-result transitionID=%@ generation=%lu contextId=%u presenter=%@ activateTypes=%@ activateInvoked=%d activateSucceeded=%d ownerAssignedSynchronously=%d sceneProtectionActiveSynchronously=%d exceptionName=%@ exceptionReason=%@ modifyPresentationContextInvoked=0 sceneMutationInvoked=0 frameMutationInvoked=0 hostRevealed=0 businessMutation=owner-activate-plus-exact-scene-protection",
          transitionID ?: @"",
          (unsigned long)generation,
          contextId,
          MFSceneOwnerHandoffRuntimeObjectToken(retainedPresenter),
          actualActivateTypes,
          activateInvoked,
          activateSucceeded,
          ownerAssignedSynchronously,
          sceneProtectionActiveSynchronously,
          exceptionName,
          exceptionReason);
    if (!activateInvoked || !activateSucceeded) {
        [self cleanupActiveOwnerV162ForGeneration:generation
                                           reason:@"activate-failed"];
        return;
    }
    if (ownerAssignedSynchronously &&
        !sceneProtectionActiveSynchronously) {
        [self cleanupActiveOwnerV162ForGeneration:generation
                                           reason:
            @"scene-protection-start-failed"];
        return;
    }
    for (NSNumber *delayValue in
            @[@0.0, @0.05, @0.25, @1.0, @3.0, @10.0]) {
        NSTimeInterval delay = delayValue.doubleValue;
        NSString *phase = [NSString stringWithFormat:
            @"post-activate-%.2f", delay];
        void (^sample)(void) = ^{
            [self sampleActiveOwnerV162WithPhase:phase
                                      generation:generation
                                       contextId:contextId];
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

- (void)observeActiveOwnerSetterV162:
        (NSDictionary<NSString *, id> *)observation {
    id retainedPresenter = nil;
    id sourceOwner = nil;
    NSUInteger generation = 0;
    uint32_t contextId = 0;
    NSUInteger pendingGeneration = 0;
    NSUInteger attemptedGeneration = 0;
    BOOL activateInvoked = NO;
    BOOL currentOwner = NO;
    BOOL sourceOwnerReleased = NO;
    NSString *sourceOwnerToken = @"";
    NSString *targetOwnerToken = @"";
    NSString *sourcePresenterToken = @"";
    NSString *sceneProtectionLeaseToken = @"";
    BOOL sceneProtectionActive = NO;
    @synchronized (self) {
        retainedPresenter = self.retainedLayerPresenterV154;
        sourceOwner = self.activeOwnerSourceOwnerV162;
        generation = self.retainedLayerPresenterGenerationV154;
        contextId = self.retainedLayerPresenterContextIdV154;
        pendingGeneration = self.activeOwnerPendingGenerationV162;
        attemptedGeneration = self.activeOwnerAttemptedGenerationV162;
        activateInvoked = self.activeOwnerActivateInvokedV162;
        currentOwner = self.activeOwnerCurrentV162;
        sourceOwnerReleased = self.activeOwnerSourceReleasedV162;
        sourceOwnerToken = self.activeOwnerSourceOwnerTokenV162 ?: @"";
        targetOwnerToken = self.activeOwnerTokenV162 ?: @"";
        sourcePresenterToken =
            self.retainedLayerTargetPresenterTokenV153 ?: @"";
        sceneProtectionLeaseToken =
            self.activeSceneProtectionLeaseTokenV162 ?: @"";
        sceneProtectionActive = self.activeSceneProtectionActiveV162;
    }
    if (retainedPresenter == nil || generation == 0 || contextId == 0) {
        return;
    }
    id previousPresenter =
        observation[@"shadowPreviousPresenterObject"];
    previousPresenter = previousPresenter == NSNull.null ? nil :
        previousPresenter;
    id newPresenter = observation[@"shadowNewPresenterObject"];
    newPresenter = newPresenter == NSNull.null ? nil : newPresenter;
    NSString *transition =
        [observation[@"handoffTransition"] isKindOfClass:NSString.class] ?
            observation[@"handoffTransition"] : @"";
    id ownerObject = observation[@"ownerObject"];
    ownerObject = ownerObject == NSNull.null ? nil : ownerObject;
    id observedScene = observation[@"sceneObject"];
    observedScene = observedScene == NSNull.null ? nil : observedScene;
    id ownerScene = observation[@"ownerSceneObject"];
    ownerScene = ownerScene == NSNull.null ? nil : ownerScene;
    NSString *expectedSceneTypes = @"";
    id expectedScene = MFSceneOwnerHandoffObjectGetter(
        retainedPresenter, @"scene", &expectedSceneTypes);
    NSString *sceneIdentifierTypes = @"";
    id sceneIdentifierValue = MFSceneOwnerHandoffObjectGetter(
        expectedScene, @"identifier", &sceneIdentifierTypes);
    NSString *sceneIdentifier =
        [sceneIdentifierValue isKindOfClass:NSString.class] ?
            sceneIdentifierValue : @"";
    NSString *ownerToken = [observation[@"ownerToken"]
        isKindOfClass:NSString.class] ? observation[@"ownerToken"] : @"";
    NSDictionary<NSString *, id> *preEvidence =
        [observation[@"prePreviousPresenterEvidence"]
            isKindOfClass:NSDictionary.class] ?
            observation[@"prePreviousPresenterEvidence"] : @{};
    NSDictionary<NSString *, id> *newEvidence =
        [observation[@"newPresenterEvidence"]
            isKindOfClass:NSDictionary.class] ?
            observation[@"newPresenterEvidence"] : @{};
    BOOL preRemote = NO;
    BOOL newRemote = NO;
    BOOL preContext = MFSceneOwnerHandoffEvidenceContainsContextV162(
        preEvidence, contextId, &preRemote);
    BOOL newContext = MFSceneOwnerHandoffEvidenceContainsContextV162(
        newEvidence, contextId, &newRemote);
    BOOL activationExpected = pendingGeneration == generation ||
        (attemptedGeneration == generation && activateInvoked &&
         !currentOwner);
    BOOL commonSetterEvidence =
        [observation[@"originalReturned"] boolValue] &&
        [observation[@"observerOnly"] boolValue] &&
        ![observation[@"argumentsMutated"] boolValue] &&
        ![observation[@"ownerStateMutated"] boolValue] &&
        [observation[@"setterRanOnMainThread"] boolValue] &&
        [observation[@"shadowTargetIntegrityValid"] boolValue] &&
        [observation[@"shadowInvocationContinuitySafe"] boolValue] &&
        [observation[@"hookTargetRelationship"]
            isEqualToString:@"owner-base"];
    BOOL freshOwnerAssignment = activationExpected &&
        previousPresenter == nil &&
        newPresenter == retainedPresenter &&
        [transition isEqualToString:@"assign-presenter"] &&
        ownerObject != nil && ownerObject != sourceOwner &&
        ownerToken.length > 0 && sourceOwnerToken.length > 0 &&
        ![ownerToken isEqualToString:sourceOwnerToken] &&
        expectedScene != nil &&
        [expectedSceneTypes isEqualToString:@"@16@0:8"] &&
        sceneIdentifier.length > 0 &&
        [sceneIdentifierTypes isEqualToString:@"@16@0:8"] &&
        observedScene == expectedScene &&
        ownerScene == expectedScene &&
        [newEvidence[@"alive"] boolValue] &&
        [newEvidence[@"relevantApplicationPresenter"] boolValue] &&
        commonSetterEvidence && newRemote && newContext;
    if (freshOwnerAssignment) {
        NSString *protectionToken = @"";
        BOOL sceneProtectionActive = NO;
#if !defined(MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY)
        NSString *presentationViewTypes = @"";
        id presentationView = MFSceneOwnerHandoffObjectGetter(
            retainedPresenter, @"presentationView", &presentationViewTypes);
        MFSceneExecutionLease *executionLease =
            [[MFSceneExecutionLease alloc]
                initWithScene:expectedScene
              sceneIdentifier:sceneIdentifier
                        reason:@"active-owner-overlap-v163"];
        MFScenePresentationLease *presentationLease = nil;
        if (executionLease != nil &&
            [presentationView isKindOfClass:UIView.class] &&
            [presentationViewTypes isEqualToString:@"@16@0:8"]) {
            presentationLease = [[MFScenePresentationLease alloc]
                initWithScene:expectedScene
                     presenter:retainedPresenter
              presentationView:presentationView
             contextIdentifier:contextId];
        }
        MFSceneSurfaceHandoff *handoff = presentationLease == nil ? nil :
            [[MFSceneSurfaceHandoff alloc]
                initWithTransitionIdentifier:
                    self.activeOwnerTransitionIdentifierV162 ?: @""
                            presentationLease:presentationLease
                               executionLease:executionLease];
        BOOL handoffPublished = handoff != nil &&
            [[MFSceneSurfaceHandoffRegistry sharedRegistry]
                publishHandoff:handoff];
        if (!handoffPublished) {
            [handoff closeWithReason:@"handoff-publish-failed"
                          completion:^(__unused NSError *error) {}];
            if (handoff == nil) {
                [executionLease invalidateWithReason:
                    @"handoff-construction-failed"];
            }
        }
        protectionToken = handoffPublished ?
            executionLease.token : @"";
        sceneProtectionActive = handoffPublished &&
            executionLease.active;
#else
        protectionToken = [[MFSceneTaskLifecycleBridge sharedBridge]
            beginProtectingSceneObject:expectedScene
                       sceneIdentifier:sceneIdentifier
                                reason:@"active-owner-overlap-v163-test"];
        sceneProtectionActive = protectionToken.length > 0;
#endif
        @synchronized (self) {
            self.activeOwnerCurrentV162 = YES;
            self.activeOwnerTokenV162 = ownerToken;
            self.activeOwnerAssignmentCountV162 += 1;
#if !defined(MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY)
            self.activeSceneSurfaceHandoffV163 = handoffPublished ? handoff : nil;
            if (handoffPublished) {
                [self.preparationObserver.knownHandoffsByScene setObject:handoff forKey:expectedScene];
            }
#endif
            self.activeSceneProtectionLeaseTokenV162 =
                protectionToken ?: @"";
            self.activeSceneProtectionActiveV162 = sceneProtectionActive;
            if (sceneProtectionActive) {
                self.activeSceneProtectionBeginCountV162 += 1;
            }
        }
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=active-owner-handoff-v162 phase=owner-assignment generation=%lu contextId=%u owner=%@ sourceOwner=%@ previousPresenter=%@ newPresenter=%@ transition=%@ ownerDistinctFromSource=1 observedScene=%@ expectedScene=%@ ownerScene=%@ sceneIdentifier=%@ preRemote=%d preContextPresent=%d newRemote=%d newContextPresent=%d viewTraversalSkippedByIdentifier=0 freshOwnerAssignment=1 setterMain=1 setterIntegrity=1 ownerAssigned=1 sceneProtectionActive=%d businessMutation=owner-activate-plus-exact-scene-protection",
              (unsigned long)generation,
              contextId,
              ownerToken,
              sourceOwnerToken,
              MFSceneOwnerHandoffRuntimeObjectToken(previousPresenter),
              MFSceneOwnerHandoffRuntimeObjectToken(newPresenter),
              transition,
              MFSceneOwnerHandoffRuntimeObjectToken(observedScene),
              MFSceneOwnerHandoffRuntimeObjectToken(expectedScene),
              MFSceneOwnerHandoffRuntimeObjectToken(ownerScene),
              sceneIdentifier,
              preRemote,
              preContext,
              newRemote,
              newContext,
              sceneProtectionActive);
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=active-owner-handoff-v162 phase=scene-protection-began generation=%lu contextId=%u scene=%@ sceneIdentifier=%@ leaseToken=%@ sceneProtectionActive=%d taskBridgeMutationInvoked=1 FBUpdateSceneTransactionInvoked=0 shellAttached=0 hostRevealed=0",
              (unsigned long)generation,
              contextId,
              MFSceneOwnerHandoffRuntimeObjectToken(expectedScene),
              sceneIdentifier,
              protectionToken ?: @"",
              sceneProtectionActive);
#if !defined(MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY)
        NSLog(@"[MeiFlow] small-window handoff stage=published-v163 transitionID=%@ generation=%lu contextId=%u scene=%@ presenter=%@ presentationView=%@ presentationViewTypes=%@ executionLease=%@ handoff=%@ published=%d makeBeforeBreak=1 shellAttached=0",
              self.activeOwnerTransitionIdentifierV162 ?: @"",
              (unsigned long)generation,
              contextId,
              MFSceneOwnerHandoffRuntimeObjectToken(expectedScene),
              MFSceneOwnerHandoffRuntimeObjectToken(retainedPresenter),
              MFSceneOwnerHandoffRuntimeObjectToken(presentationView),
              presentationViewTypes,
              executionLease.token ?: @"",
              handoff.identifier ?: @"",
              handoffPublished);
#endif
        return;
    }
    BOOL exactSourceRelease = currentOwner && !sourceOwnerReleased &&
        sourceOwnerToken.length > 0 &&
        [ownerToken isEqualToString:sourceOwnerToken] &&
        previousPresenter != nil &&
        [MFSceneOwnerHandoffRuntimeObjectToken(previousPresenter)
            isEqualToString:sourcePresenterToken] &&
        newPresenter == nil &&
        [transition isEqualToString:@"release-to-nil"];
    if (exactSourceRelease) {
#if !defined(MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY)
        MFSceneSurfaceHandoff *businessHandoff = nil;
#endif
        @synchronized (self) {
            self.activeOwnerSourceReleasedV162 = YES;
            self.activeOwnerSourceReleaseCountV162 += 1;
            self.activeOwnerSourceOwnerV162 = nil;
#if !defined(MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY)
            businessHandoff = self.activeSceneSurfaceHandoffV163;
#endif
        }
        BOOL businessHandoffNotified = NO;
#if !defined(MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY)
        businessHandoffNotified = [businessHandoff
            observeSourceOwnerReleaseForScene:expectedScene];
#endif
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=active-owner-handoff-v162 phase=source-owner-release-observed generation=%lu contextId=%u sourceOwner=%@ sourcePresenter=%@ targetOwner=%@ targetPresenter=%@ transition=%@ targetOwnerCurrent=1 sourceOwnerReleased=1 sceneProtectionActive=%d sceneProtectionLeaseToken=%@ businessHandoffNotified=%d businessMutation=exact-scene-protection-remains-active",
              (unsigned long)generation,
              contextId,
              sourceOwnerToken,
              MFSceneOwnerHandoffRuntimeObjectToken(previousPresenter),
              targetOwnerToken,
              MFSceneOwnerHandoffRuntimeObjectToken(retainedPresenter),
              transition,
              sceneProtectionActive,
              sceneProtectionLeaseToken,
              businessHandoffNotified);
        return;
    }
    BOOL exactTargetOwner = targetOwnerToken.length > 0 &&
        [ownerToken isEqualToString:targetOwnerToken];
    BOOL activeReleased = exactTargetOwner &&
        previousPresenter == retainedPresenter && newPresenter == nil &&
        [transition isEqualToString:@"release-to-nil"];
    BOOL activeReplaced = previousPresenter == retainedPresenter &&
        exactTargetOwner && newPresenter != nil &&
        newPresenter != retainedPresenter;
    if (!activeReleased && !activeReplaced) {
        return;
    }
    @synchronized (self) {
        self.activeOwnerCurrentV162 = NO;
    }
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=active-owner-handoff-v162 phase=%@ generation=%lu contextId=%u owner=%@ previousPresenter=%@ replacementPresenter=%@ activateInvoked=%d preRemote=%d preContextPresent=%d newRemote=%d newContextPresent=%d ownerTransferred=0 businessMutation=0",
          activeReleased ? @"owner-release" : @"owner-replace",
          (unsigned long)generation,
          contextId,
          ownerToken,
          MFSceneOwnerHandoffRuntimeObjectToken(previousPresenter),
          MFSceneOwnerHandoffRuntimeObjectToken(newPresenter),
          activateInvoked,
          preRemote,
          preContext,
          newRemote,
          newContext);
}

- (void)sampleActiveOwnerV162WithPhase:(NSString *)phase
                             generation:(NSUInteger)generation
                              contextId:(uint32_t)contextId {
    id presenter = nil;
    BOOL currentOwner = NO;
    BOOL activateInvoked = NO;
    BOOL activateSucceeded = NO;
    NSString *ownerToken = @"";
    NSString *sourceOwnerToken = @"";
    BOOL sourceOwnerReleased = NO;
    NSString *sceneProtectionLeaseToken = @"";
    BOOL sceneProtectionActive = NO;
    BOOL stateCurrent = NO;
    @synchronized (self) {
        stateCurrent = self.retainedLayerPresenterGenerationV154 ==
                generation &&
            self.retainedLayerPresenterContextIdV154 == contextId &&
            !self.activeOwnerCleanupStartedV162;
        presenter = stateCurrent ? self.retainedLayerPresenterV154 : nil;
        currentOwner = self.activeOwnerCurrentV162;
        activateInvoked = self.activeOwnerActivateInvokedV162;
        activateSucceeded = self.activeOwnerActivateSucceededV162;
        ownerToken = self.activeOwnerTokenV162 ?: @"";
        sourceOwnerToken = self.activeOwnerSourceOwnerTokenV162 ?: @"";
        sourceOwnerReleased = self.activeOwnerSourceReleasedV162;
        sceneProtectionLeaseToken =
            self.activeSceneProtectionLeaseTokenV162 ?: @"";
        sceneProtectionActive = self.activeSceneProtectionActiveV162;
    }
    if (!stateCurrent || presenter == nil) {
        return;
    }
    NSDictionary<NSString *, id> *evidence =
        MFSceneOwnerHandoffPresenterEvidenceV148(presenter);
    NSDictionary<NSString *, id> *viewEvidence =
        [evidence[@"viewEvidence"] isKindOfClass:NSDictionary.class] ?
            evidence[@"viewEvidence"] : @{};
    BOOL remote = NO;
    BOOL contextPresent =
        MFSceneOwnerHandoffEvidenceContainsContextV162(
            evidence, contextId, &remote
        );
    NSUInteger hostCount =
        [viewEvidence[@"layerContextEvidence"] count];
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=active-owner-handoff-v162 phase=%@ generation=%lu contextId=%u presenter=%@ presenterAlive=%d activateInvoked=%d activateSucceeded=%d currentOwner=%d owner=%@ sourceOwner=%@ sourceOwnerReleased=%d sceneProtectionActive=%d sceneProtectionLeaseToken=%@ presentationView=%@ viewBounds=%@ remote=%d hostCount=%lu sourceContextPresent=%d cleanupStarted=0 modifyPresentationContextInvoked=0 sceneMutationInvoked=0 frameMutationInvoked=0 hostRevealed=0 businessMutation=exact-scene-protection-only",
          phase ?: @"",
          (unsigned long)generation,
          contextId,
          MFSceneOwnerHandoffRuntimeObjectToken(presenter),
          [evidence[@"alive"] boolValue],
          activateInvoked,
          activateSucceeded,
          currentOwner,
          ownerToken,
          sourceOwnerToken,
          sourceOwnerReleased,
          sceneProtectionActive,
          sceneProtectionLeaseToken,
          viewEvidence[@"rootViewToken"] ?: @"",
          viewEvidence[@"rootBounds"] ?: @"",
          remote,
          (unsigned long)hostCount,
          contextPresent);
    [self recordSceneLayerTargetMatchV157ForPresenter:presenter
                                               phase:
        [NSString stringWithFormat:@"v162-%@", phase ?: @""]
                                        transitionID:
        self.activeOwnerTransitionIdentifierV162 ?: @""
                                          generation:generation
                                           contextId:contextId
                                          ownerToken:ownerToken];
    BOOL ownerSurfaceCheckpoint =
        [phase isEqualToString:@"post-activate-0.25"] ||
        [phase isEqualToString:@"post-activate-1.00"] ||
        [phase isEqualToString:@"post-activate-3.00"] ||
        [phase isEqualToString:@"post-activate-10.00"];
    if (ownerSurfaceCheckpoint &&
        (!currentOwner || !sceneProtectionActive ||
         !remote || !contextPresent)) {
        [self cleanupActiveOwnerV162ForGeneration:generation
                                           reason:
            !currentOwner ? @"owner-assignment-timeout" :
                (!sceneProtectionActive ? @"scene-protection-lost" :
                    @"source-context-host-missing")];
        return;
    }
    if ([phase isEqualToString:@"post-activate-3.00"] &&
        !sourceOwnerReleased) {
        [self cleanupActiveOwnerV162ForGeneration:generation
                                           reason:
            @"source-owner-release-timeout"];
    }
}

- (void)cleanupActiveOwnerV162ForGeneration:(NSUInteger)generation
                                      reason:(NSString *)reason {
    id presenter = nil;
    uint32_t contextId = 0;
    BOOL activateInvoked = NO;
    BOOL wasCurrentOwner = NO;
    NSString *transitionID = @"";
    NSString *sceneProtectionLeaseToken = @"";
    BOOL wasSceneProtectionActive = NO;
    MFSceneSurfaceHandoff *surfaceHandoff = nil;
    @synchronized (self) {
        BOOL current = generation > 0 &&
            self.retainedLayerPresenterGenerationV154 == generation &&
            self.retainedLayerPresenterV154 != nil &&
            !self.activeOwnerCleanupStartedV162;
        if (!current) {
            return;
        }
        self.activeOwnerCleanupStartedV162 = YES;
        presenter = self.retainedLayerPresenterV154;
        contextId = self.retainedLayerPresenterContextIdV154;
        activateInvoked = self.activeOwnerActivateInvokedV162;
        wasCurrentOwner = self.activeOwnerCurrentV162;
        transitionID = self.activeOwnerTransitionIdentifierV162 ?: @"";
        sceneProtectionLeaseToken =
            self.activeSceneProtectionLeaseTokenV162 ?: @"";
        wasSceneProtectionActive = self.activeSceneProtectionActiveV162;
        surfaceHandoff = self.activeSceneSurfaceHandoffV163;
    }
    BOOL handoffClaimed = NO;
#if !defined(MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY)
    handoffClaimed = surfaceHandoff.claimed;
#endif
    BOOL sceneProtectionEndInvoked = wasSceneProtectionActive &&
        sceneProtectionLeaseToken.length > 0 && !handoffClaimed;
#if !defined(MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY)
    if (surfaceHandoff != nil && !handoffClaimed) {
        [[MFSceneSurfaceHandoffRegistry sharedRegistry]
            discardHandoff:surfaceHandoff
                    reason:reason ?: @"active-owner-cleanup"];
    }
#endif
    BOOL sceneProtectionEnded = handoffClaimed ? NO :
#if !defined(MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY)
        (surfaceHandoff != nil ?
            !surfaceHandoff.executionLease.active :
            (!sceneProtectionEndInvoked ||
                [[MFSceneTaskLifecycleBridge sharedBridge]
                    stopProtectingSceneLeaseToken:sceneProtectionLeaseToken
                                          reason:
                        reason ?: @"active-owner-cleanup"]));
#else
        (!sceneProtectionEndInvoked ||
            [[MFSceneTaskLifecycleBridge sharedBridge]
                stopProtectingSceneLeaseToken:sceneProtectionLeaseToken
                                      reason:
                    reason ?: @"active-owner-cleanup"]);
#endif
    @synchronized (self) {
        if ([self.activeSceneProtectionLeaseTokenV162
                isEqualToString:sceneProtectionLeaseToken]) {
            self.activeSceneProtectionActiveV162 = NO;
            self.activeSceneProtectionLeaseTokenV162 = @"";
            if (sceneProtectionEndInvoked && sceneProtectionEnded) {
                self.activeSceneProtectionEndCountV162 += 1;
            }
        }
    }
    NSString *deactivateTypes = @"";
    BOOL deactivateInvoked = NO;
    NSString *deactivateExceptionName = @"";
    NSString *deactivateExceptionReason = @"";
    BOOL deactivated = handoffClaimed || surfaceHandoff != nil ||
        !activateInvoked ||
        MFSceneOwnerHandoffSendVoidExactV162(
            presenter,
            "deactivate",
            &deactivateTypes,
            &deactivateInvoked,
            &deactivateExceptionName,
            &deactivateExceptionReason
        );
    NSString *invalidateTypes = @"";
    BOOL invalidateInvoked = NO;
    NSString *invalidateExceptionName = @"";
    NSString *invalidateExceptionReason = @"";
    BOOL invalidated = handoffClaimed || surfaceHandoff != nil ||
        MFSceneOwnerHandoffInvalidateInactivePresenterV154(
            presenter,
            &invalidateTypes,
            &invalidateInvoked,
            &invalidateExceptionName,
            &invalidateExceptionReason
        );
    @synchronized (self) {
        if (self.retainedLayerPresenterGenerationV154 == generation &&
            self.retainedLayerPresenterV154 == presenter) {
            if (self.retainedLayerTargetV153 != nil) {
                self.layerTargetReleaseCountV153 += 1;
            }
            self.retainedLayerTargetV153 = nil;
            self.retainedLayerTargetContextIdV153 = 0;
            self.retainedLayerTargetSceneTokenV153 = @"";
            self.retainedLayerTargetPresenterTokenV153 = @"";
            self.retainedLayerPresenterV154 = nil;
            self.retainedLayerPresenterIdentifierV154 = @"";
            self.retainedLayerPresenterContextIdV154 = 0;
            self.retainedLayerPresenterGenerationV154 = 0;
            self.retainedLayerPresenterCreatedAtV154 = nil;
            self.activeOwnerPendingGenerationV162 = 0;
            self.activeOwnerActivateInvokedV162 = NO;
            self.activeOwnerActivateSucceededV162 = NO;
            self.activeOwnerCurrentV162 = NO;
            self.activeOwnerSourceOwnerV162 = nil;
            self.activeOwnerSourceOwnerTokenV162 = @"";
            self.activeOwnerSourceReleasedV162 = NO;
            self.activeOwnerTokenV162 = @"";
            self.activeOwnerTransitionIdentifierV162 = @"";
            self.activeSceneProtectionLeaseTokenV162 = @"";
            self.activeSceneProtectionActiveV162 = NO;
            self.activeSceneSurfaceHandoffV163 = nil;
            self.activeOwnerCleanupCountV162 += 1;
            if (invalidated) {
                self.layerPresenterInvalidateCountV154 += 1;
            } else {
                self.layerPresenterInvalidateFailureCountV154 += 1;
            }
        }
    }
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=active-owner-handoff-v162 phase=cleanup reason=%@ transitionID=%@ generation=%lu contextId=%u presenter=%@ activateWasInvoked=%d wasCurrentOwner=%d wasSceneProtectionActive=%d sceneProtectionLeaseToken=%@ sceneProtectionEndInvoked=%d sceneProtectionEnded=%d deactivateTypes=%@ deactivateInvoked=%d deactivateSucceeded=%d deactivateExceptionName=%@ deactivateExceptionReason=%@ invalidateTypes=%@ invalidateInvoked=%d invalidateSucceeded=%d invalidateExceptionName=%@ invalidateExceptionReason=%@ presenterRetained=0 handoffClaimed=%d cleanupAuthority=%@ businessMutation=bounded-scene-protection-owner-cleanup",
          reason ?: @"",
          transitionID,
          (unsigned long)generation,
          contextId,
          MFSceneOwnerHandoffRuntimeObjectToken(presenter),
          activateInvoked,
          wasCurrentOwner,
          wasSceneProtectionActive,
          sceneProtectionLeaseToken,
          sceneProtectionEndInvoked,
          sceneProtectionEnded,
          deactivateTypes,
          deactivateInvoked,
          deactivated,
          deactivateExceptionName,
          deactivateExceptionReason,
          invalidateTypes,
          invalidateInvoked,
          invalidated,
          invalidateExceptionName,
          invalidateExceptionReason,
          handoffClaimed,
          handoffClaimed ? @"claimed-session" : @"observer");
}


- (void)consumePreparationObservation:(NSDictionary *)diagnosticObservation {
    [self maybeCreateRetainedLayerTargetV153ForObservation:
        diagnosticObservation];
    [self maybeCreateInactiveLayerPresenterV154ForObservation:
        diagnosticObservation];
    [self observeActiveOwnerSetterV162:diagnosticObservation];
    if ([diagnosticObservation[@"handoffTransition"]
            isEqualToString:@"release-to-nil"]) {
        id previousPresenter =
            diagnosticObservation[@"shadowPreviousPresenterObject"];
        previousPresenter = previousPresenter == NSNull.null ? nil :
            previousPresenter;
        NSUInteger generation = 0;
        uint32_t contextId = 0;
        NSString *transitionIdentifier = @"";
        @synchronized (self) {
            generation = self.retainedLayerPresenterGenerationV154;
            contextId = self.retainedLayerPresenterContextIdV154;
            transitionIdentifier =
                self.targetLayerMatchTransitionIdentifierV157 ?: @"";
        }
        if (previousPresenter != nil && generation > 0 && contextId > 0) {
            [self recordSceneLayerTargetMatchV157ForPresenter:previousPresenter
                                                  phase:@"owner-release-post"
                                           transitionID:transitionIdentifier
                                             generation:generation
                                              contextId:contextId
                                             ownerToken:
                diagnosticObservation[@"ownerToken"] ?: @""];
        }
    }
}

- (void)recordMainThreadObservation:
        (NSDictionary<NSString *, id> *)observation {
    NSAssert(NSThread.isMainThread,
             @"Presenter owner observations must be delivered on main");
    NSMutableDictionary<NSString *, id> *diagnosticObservation =
        [observation mutableCopy];
    id scene = diagnosticObservation[@"sceneObject"];
    if (scene == NSNull.null || scene == nil) scene = diagnosticObservation[@"shadowPreviousPresenterSceneObject"];
    if (scene == NSNull.null) scene = nil;
    BOOL relevant = [diagnosticObservation[@"newPresenterEvidence"][@"relevantApplicationPresenter"] boolValue] ||
        [diagnosticObservation[@"prePreviousPresenterEvidence"][@"relevantApplicationPresenter"] boolValue];
    MFSceneOwnerHandoffController *scope = [self preparationWorkerForScene:scene create:relevant];
    [scope consumePreparationObservation:diagnosticObservation];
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
        [scope logRetainedLayerTargetV153WithPhase:@"setter-observation"
                                       transition:
            diagnosticObservation[@"handoffTransition"] ?: @""
                                         sequence:
            [diagnosticObservation[@"shadowSequence"] unsignedIntegerValue]
                                      preEvidence:preEvidence
                                     postEvidence:postEvidence];
        [scope logRetainedLayerPresenterV154WithPhase:
            @"setter-observation"
                                               transition:
            diagnosticObservation[@"handoffTransition"] ?: @""
                                                 sequence:
            [diagnosticObservation[@"shadowSequence"]
                unsignedIntegerValue]];
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=presenter-handoff-setter-v148 transition=%@ owner=%@ ownerClass=%@ sequence=%@ setterMain=%@ preAlive=%d prePresenter=%@ preIdentifier=%@ preView=%@ preViewBounds=%@ preRemote=%d postAlive=%d postPresenter=%@ postView=%@ postRemote=%d newAlive=%d newPresenter=%@ newIdentifier=%@ newView=%@ newRemote=%d observerOnly=1 argumentsMutated=0 ownerStateMutated=0",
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
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=presenter-handoff-view-v148 transition=%@ owner=%@ sequence=%@ preApplicationView=%@ preApplicationBounds=%@ preApplicationWindow=%@ preHandle=%@ preSceneIdentifier=%@ preCandidateLayers=%@ preContentsLayers=%@ postApplicationView=%@ postApplicationBounds=%@ postApplicationWindow=%@ postHandle=%@ postCandidateLayers=%@ postContentsLayers=%@ newApplicationView=%@ newApplicationBounds=%@ newHandle=%@ newSceneIdentifier=%@ newCandidateLayers=%@ newContentsLayers=%@ observerOnly=1",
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
            MFVerboseLog(@"[MeiFlow] small-window evidence stage=presenter-geometry-v149 transition=%@ phase=%@ presenter=%@ identifier=%@ presentationView=%@ rootFrame=%@ rootBounds=%@ rootTransform=%@ rootWindow=%@ rootLayer=%@ rootLayerFrame=%@ rootLayerBounds=%@ rootLayerAffine=%@ applicationView=%@ applicationFrame=%@ applicationBounds=%@ applicationTransform=%@ applicationWindow=%@ firstCandidateLayer=%@ firstCandidateClass=%@ firstCandidateFrame=%@ firstCandidateBounds=%@ firstCandidateAffine=%@ candidateLayers=%@ contentsLayers=%@ concreteRemoteLayer=%d observerOnly=1 newGeometrySetterInvoked=0 ownerSetterInvoked=0 presentationViewFrameMutated=0 clientOrientationMutated=0",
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
            MFVerboseLog(@"[MeiFlow] small-window evidence stage=presenter-layer-context-v152 transition=%@ phase=%@ presenter=%@ identifier=%@ scene=%@ sceneHandle=%@ presentationView=%@ viewBounds=%@ layerContexts=%@ readOnly=1 zeroArgumentGettersOnly=1 targetFactoryInvoked=0 layerTargetConstructed=0 createForLayerTargetInvoked=0 ownerStateMutated=0 businessMutation=0",
                  diagnosticObservation[@"handoffTransition"] ?: @"",
                  entry[@"phase"] ?: @"",
                  evidence[@"presenterToken"] ?: @"",
                  evidence[@"identifier"] ?: @"",
                  evidence[@"sceneToken"] ?: @"",
                  viewEvidence[@"sceneHandleToken"] ?: @"",
                  viewEvidence[@"rootViewToken"] ?: @"",
                  viewEvidence[@"rootBounds"] ?: @"",
                  viewEvidence[@"layerContextEvidence"] ?: @[]);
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

    MFSceneOwnerHandoffObservationBlock callback = nil;
    @synchronized (self) {
        self.lastObservation = [diagnosticObservation copy];
        self.observationCount += 1;
        if ([diagnosticObservation[@"handoffRelevant"] boolValue]) {
            self.lastHandoffEvidence = [diagnosticObservation copy];
            self.handoffEvidenceCount += 1;
        }
        [self.observationHistory addObject:self.lastObservation];
        while (self.observationHistory.count >
               MFSceneOwnerHandoffHistoryLimit) {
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
    NSMutableArray *scopes = [NSMutableArray array];
    if (!self.preparationWorker) {
        for (MFSceneOwnerHandoffController *worker in self.preparationWorkers.allValues) {
            [scopes addObject:[worker diagnosticSnapshot]];
        }
    }
    @synchronized (self) {
        return @{
            @"preparationSceneToken": MFSceneOwnerHandoffRuntimeObjectToken(self.preparationScene),
            @"preparationScopes": scopes,
            @"preparationIsSceneScoped": @YES,
            @"ownerClassName": MFSceneOwnerHandoffClassName,
            @"selector": MFSceneOwnerHandoffSetterName,
            @"expectedMethodTypes": [NSString stringWithUTF8String:
                MFSceneOwnerHandoffExpectedSetterTypes],
            @"activeGetterName":
                MFSceneOwnerHandoffActiveGetterName,
            @"expectedActiveGetterTypes": [NSString stringWithUTF8String:
                MFSceneOwnerHandoffExpectedActiveGetterTypes],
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
                @(MFSceneOwnerHandoffTargetDiagnosticsLimit),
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
            @"layerTargetFactoryInvocationCountV153":
                @(self.layerTargetFactoryInvocationCountV153),
            @"layerTargetFactorySuccessCountV153":
                @(self.layerTargetFactorySuccessCountV153),
            @"layerTargetReleaseCountV153":
                @(self.layerTargetReleaseCountV153),
            @"retainedLayerTargetGenerationV153":
                @(self.retainedLayerTargetGenerationV153),
            @"retainedLayerTargetContextIdV153":
                @(self.retainedLayerTargetContextIdV153),
            @"retainedLayerTargetPresentV153":
                @(self.retainedLayerTargetV153 != nil),
            @"retainedLayerTargetTokenV153":
                MFSceneOwnerHandoffRuntimeObjectToken(
                    self.retainedLayerTargetV153),
            @"retainedLayerTargetClassV153":
                MFSceneOwnerHandoffRuntimeClassToken(
                    self.retainedLayerTargetV153),
            @"retainedLayerTargetSceneTokenV153":
                self.retainedLayerTargetSceneTokenV153 ?: @"",
            @"retainedLayerTargetPresenterTokenV153":
                self.retainedLayerTargetPresenterTokenV153 ?: @"",
            @"layerTargetRetentionSecondsV153":
                @(MFSceneOwnerHandoffLayerTargetRetentionSecondsV153),
            @"layerTargetPresenterInvokedV153": @NO,
            @"sourcePresenterRetainedV153": @NO,
            @"layerPresenterCreateCountV154":
                @(self.layerPresenterCreateCountV154),
            @"layerPresenterCreateSuccessCountV154":
                @(self.layerPresenterCreateSuccessCountV154),
            @"layerPresenterInvalidateCountV154":
                @(self.layerPresenterInvalidateCountV154),
            @"layerPresenterInvalidateFailureCountV154":
                @(self.layerPresenterInvalidateFailureCountV154),
            @"pendingLayerPresenterGenerationV154":
                @(self.pendingLayerPresenterGenerationV154),
            @"retainedLayerPresenterGenerationV154":
                @(self.retainedLayerPresenterGenerationV154),
            @"retainedLayerPresenterPresentV154":
                @(self.retainedLayerPresenterV154 != nil),
            @"retainedLayerPresenterTokenV154":
                MFSceneOwnerHandoffRuntimeObjectToken(
                    self.retainedLayerPresenterV154),
            @"retainedLayerPresenterClassV154":
                MFSceneOwnerHandoffRuntimeClassToken(
                    self.retainedLayerPresenterV154),
            @"retainedLayerPresenterIdentifierV154":
                self.retainedLayerPresenterIdentifierV154 ?: @"",
            @"retainedLayerPresenterContextIdV154":
                @(self.retainedLayerPresenterContextIdV154),
            @"inactivePresenterRetentionSecondsV154":
                @(MFSceneOwnerHandoffInactivePresenterRetentionSecondsV154),
            @"presenterActivatedV154": @NO,
            @"activateInvokedV154": @NO,
            @"modifyPresentationContextInvokedV154": @NO,
            @"sourcePresenterRetainedV154": @NO,
            @"targetLayerMatchObserverInstalledV157":
                @(self.targetLayerMatchObserverInstalledV157),
            @"targetLayerMatchScheduledGenerationV157":
                @(self.targetLayerMatchScheduledGenerationV157),
            @"targetLayerMatchTransitionIdentifierV157":
                self.targetLayerMatchTransitionIdentifierV157 ?: @"",
            @"targetLayerMatchSampleCountV157":
                @(self.targetLayerMatchSampleCountV157),
            @"targetLayerMatchCandidateCountV157":
                @(self.targetLayerMatchCandidateCountV157),
            @"targetLayerMatchInvocationCountV157":
                @(self.targetLayerMatchInvocationCountV157),
            @"targetLayerMatchTrueCountV157":
                @(self.targetLayerMatchTrueCountV157),
            @"targetLayerMatchExceptionCountV157":
                @(self.targetLayerMatchExceptionCountV157),
            @"targetLayerMatchPolicyV157":
                @"exact-target-matches-scene-layer-contextID-read-only",
            @"activeOwnerAttemptedGenerationV162":
                @(self.activeOwnerAttemptedGenerationV162),
            @"activeOwnerPendingGenerationV162":
                @(self.activeOwnerPendingGenerationV162),
            @"activeOwnerActivateInvokedV162":
                @(self.activeOwnerActivateInvokedV162),
            @"activeOwnerActivateSucceededV162":
                @(self.activeOwnerActivateSucceededV162),
            @"activeOwnerCurrentV162": @(self.activeOwnerCurrentV162),
            @"activeOwnerCleanupStartedV162":
                @(self.activeOwnerCleanupStartedV162),
            @"activeOwnerSourceOwnerPresentV162":
                @(self.activeOwnerSourceOwnerV162 != nil),
            @"activeOwnerSourceOwnerTokenV162":
                self.activeOwnerSourceOwnerTokenV162 ?: @"",
            @"activeOwnerSourceReleasedV162":
                @(self.activeOwnerSourceReleasedV162),
            @"activeOwnerTokenV162": self.activeOwnerTokenV162 ?: @"",
            @"activeOwnerTransitionIdentifierV162":
                self.activeOwnerTransitionIdentifierV162 ?: @"",
            @"activeSceneProtectionLeaseTokenV162":
                self.activeSceneProtectionLeaseTokenV162 ?: @"",
            @"activeSceneProtectionActiveV162":
                @(self.activeSceneProtectionActiveV162),
            @"activeOwnerActivateInvocationCountV162":
                @(self.activeOwnerActivateInvocationCountV162),
            @"activeOwnerActivateSuccessCountV162":
                @(self.activeOwnerActivateSuccessCountV162),
            @"activeOwnerAssignmentCountV162":
                @(self.activeOwnerAssignmentCountV162),
            @"activeOwnerSourceReleaseCountV162":
                @(self.activeOwnerSourceReleaseCountV162),
            @"activeOwnerCleanupCountV162":
                @(self.activeOwnerCleanupCountV162),
            @"activeSceneProtectionBeginCountV162":
                @(self.activeSceneProtectionBeginCountV162),
            @"activeSceneProtectionEndCountV162":
                @(self.activeSceneProtectionEndCountV162),
            @"activeOwnerPolicyV162":
                @"prepare-fresh-target-canonical-identifier-plus-protection",
            @"lastHandoffEvidence": self.lastHandoffEvidence ?: @{},
            @"observationCount": @(self.observationCount),
            @"historyLimit": @(MFSceneOwnerHandoffHistoryLimit),
            @"lastObservation": self.lastObservation ?: @{},
            @"observationHistory":
                [self.observationHistory copy] ?: @[],
            @"callbackConfigured": @(self.storedObserverBlock != nil),
            @"callbackDelivery": @"main-thread-after-original-returned",
            @"lastObserverExceptionName":
                self.lastObserverExceptionName ?: @"",
            @"observerOnly": @NO,
            @"argumentsMutated": @NO,
            @"ownerStateMutated":
                @(self.activeOwnerActivateInvocationCountV162 > 0),
            @"workspaceClassificationPerformed": @NO,
            @"retainsSceneObjectsInHistory": @NO
        };
    }
}

@end
