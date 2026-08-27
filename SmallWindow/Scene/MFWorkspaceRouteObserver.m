#import "MFWorkspaceRouteObserver.h"

#import "MFSceneOrientationAuthorityProbe.h"

#import <objc/message.h>
#import <objc/runtime.h>
#import <substrate.h>

typedef void (*MFWorkspaceOpenRouteImplementation)(
    id receiver,
    SEL selector,
    id requestOrApplication,
    id options,
    id activationSettings,
    id origin,
    id result
);

static MFWorkspaceOpenRouteImplementation MFWorkspaceOriginalGeneric = NULL;
static MFWorkspaceOpenRouteImplementation MFWorkspaceOriginalTrusted = NULL;
static MFWorkspaceOpenRouteImplementation MFWorkspaceOriginalUntrusted = NULL;
static __weak MFWorkspaceRouteObserver *MFWorkspaceObserverInstance = nil;

static char MFWorkspaceUnqualifiedType(const char *types) {
    if (types == NULL) {
        return '\0';
    }
    while (*types == 'r' || *types == 'n' || *types == 'N' ||
           *types == 'o' || *types == 'O' || *types == 'R' ||
           *types == 'V') {
        types += 1;
    }
    return *types;
}

static NSString *MFWorkspaceMethodTypes(Method method) {
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : [NSString stringWithUTF8String:types];
}

static BOOL MFWorkspaceOpenRouteContract(Method method) {
    if (method == NULL || method_getNumberOfArguments(method) != 7) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    BOOL safe = MFWorkspaceUnqualifiedType(returnType) == 'v';
    free(returnType);
    for (unsigned int index = 2; safe && index < 7; index += 1) {
        char *argumentType = method_copyArgumentType(method, index);
        safe = MFWorkspaceUnqualifiedType(argumentType) == '@';
        free(argumentType);
    }
    return safe;
}

static BOOL MFWorkspaceObjectGetterContract(Method method) {
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    char baseType = MFWorkspaceUnqualifiedType(returnType);
    free(returnType);
    return baseType == '@' || baseType == '#';
}

static id MFWorkspaceObjectGetter(id object, NSString *selectorName) {
    if (object == nil || selectorName.length == 0) {
        return nil;
    }
    SEL selector = NSSelectorFromString(selectorName);
    Method method = class_getInstanceMethod([object class], selector);
    if (!MFWorkspaceObjectGetterContract(method)) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        return sendObject(object, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static NSString *MFWorkspaceStringFromValue(id value) {
    if ([value isKindOfClass:NSString.class] && [value length] > 0) {
        return value;
    }
    for (NSString *selectorName in @[
            @"bundleIdentifier", @"bundleID", @"displayIdentifier",
            @"identifier"
        ]) {
        id candidate = MFWorkspaceObjectGetter(value, selectorName);
        if ([candidate isKindOfClass:NSString.class] &&
            [candidate length] > 0) {
            return candidate;
        }
    }
    return @"";
}

static id MFWorkspaceValueForKey(id object, NSString *key) {
    if (object == nil || key.length == 0) {
        return nil;
    }
    if ([object isKindOfClass:NSDictionary.class]) {
        return [(NSDictionary *)object objectForKey:key];
    }
    for (NSString *selectorName in @[
            @"objectForKeyedSubscript:", @"objectForKey:"
        ]) {
        Method method = class_getInstanceMethod(
            [object class], NSSelectorFromString(selectorName));
        if (method == NULL || method_getNumberOfArguments(method) != 3) {
            continue;
        }
        char *returnType = method_copyReturnType(method);
        char *argumentType = method_copyArgumentType(method, 2);
        BOOL safe = MFWorkspaceUnqualifiedType(returnType) == '@' &&
            MFWorkspaceUnqualifiedType(argumentType) == '@';
        free(returnType);
        free(argumentType);
        if (!safe) {
            continue;
        }
        @try {
            id (*sendObjectWithObject)(id, SEL, id) = (void *)objc_msgSend;
            id value = sendObjectWithObject(
                object, NSSelectorFromString(selectorName), key);
            if (value != nil) {
                return value;
            }
        } @catch (__unused NSException *exception) {
            return nil;
        }
    }
    return nil;
}

static NSString *MFWorkspaceTargetBundleIdentifier(id requestOrApplication) {
    if ([requestOrApplication isKindOfClass:NSString.class] &&
        [requestOrApplication length] > 0) {
        return requestOrApplication;
    }
    for (NSString *selectorName in @[
            @"targetBundleID", @"bundleIdentifier", @"displayIdentifier",
            @"identifier"
        ]) {
        id value = MFWorkspaceObjectGetter(requestOrApplication, selectorName);
        if ([value isKindOfClass:NSString.class] && [value length] > 0) {
            return value;
        }
    }
    id application = MFWorkspaceObjectGetter(requestOrApplication,
                                              @"application");
    if (application != nil && application != requestOrApplication) {
        for (NSString *selectorName in @[
                @"targetBundleID", @"bundleIdentifier",
                @"displayIdentifier", @"identifier"
            ]) {
            id value = MFWorkspaceObjectGetter(application, selectorName);
            if ([value isKindOfClass:NSString.class] &&
                [value length] > 0) {
                return value;
            }
        }
    }
    return @"";
}

static NSString *MFWorkspaceSourceBundleIdentifier(id options,
                                                    id origin,
                                                    id *payloadOut,
                                                    NSString **resolutionOut) {
    id payload = MFWorkspaceValueForKey(options, @"__PayloadOptions");
    if (payload == nil) {
        payload = MFWorkspaceValueForKey(options, @"payloadOptions");
    }
    if (payloadOut != NULL) {
        *payloadOut = payload;
    }
    for (id container in @[payload ?: NSNull.null,
                            options ?: NSNull.null]) {
        if (container == NSNull.null) {
            continue;
        }
        for (NSString *key in @[
                @"UIApplicationLaunchOptionsSourceApplicationKey",
                @"SourceBundleID", @"sourceBundleID"
            ]) {
            NSString *source = MFWorkspaceStringFromValue(
                MFWorkspaceValueForKey(container, key));
            if (source.length > 0) {
                if (resolutionOut != NULL) {
                    *resolutionOut = container == payload ?
                        [@"payload:" stringByAppendingString:key] :
                        [@"options:" stringByAppendingString:key];
                }
                return source;
            }
        }
    }
    for (NSString *selectorName in @[
            @"bundleIdentifier", @"bundleID", @"displayIdentifier",
            @"identifier"
        ]) {
        id value = MFWorkspaceObjectGetter(origin, selectorName);
        if ([value isKindOfClass:NSString.class] && [value length] > 0) {
            if (resolutionOut != NULL) {
                *resolutionOut = [@"origin:" stringByAppendingString:
                    selectorName];
            }
            return value;
        }
    }
    if (resolutionOut != NULL) {
        *resolutionOut = @"unresolved";
    }
    return @"";
}

static NSDictionary<NSString *, id> *MFWorkspaceObjectSnapshot(id object) {
    return @{
        @"class": object == nil ? @"" : NSStringFromClass([object class]),
        @"token": object == nil ? @"" :
            [NSString stringWithFormat:@"%p", (__bridge void *)object]
    };
}

@interface MFWorkspaceRouteObserver ()

@property (nonatomic, assign) BOOL hooksInstalled;
@property (nonatomic, copy) NSDictionary<NSString *, id> *hookContracts;
@property (nonatomic, copy) NSDictionary<NSString *, id> *lastObservation;
@property (nonatomic, strong)
    NSMutableArray<NSDictionary<NSString *, id> *> *observationHistory;
@property (nonatomic, assign) NSUInteger observationCount;
@property (nonatomic, copy) NSString *lastObserverExceptionName;

- (void)recordSelector:(SEL)selector
                 route:(NSString *)route
                 stage:(NSString *)stage
               request:(id)request
               options:(id)options
            activation:(id)activation
                origin:(id)origin
                result:(id)result;

@end


static void MFWorkspaceEmit(SEL selector,
                            NSString *route,
                            NSString *stage,
                            id request,
                            id options,
                            id activation,
                            id origin,
                            id result) {
    MFWorkspaceRouteObserver *observer = MFWorkspaceObserverInstance;
    if (observer == nil) {
        return;
    }
    @try {
        [observer recordSelector:selector
                           route:route
                           stage:stage
                         request:request
                         options:options
                      activation:activation
                          origin:origin
                          result:result];
    } @catch (__unused NSException *exception) {
        // Observation must never change the native Workspace route.
    }
}

static void MFWorkspaceHookGeneric(id receiver,
                                   SEL selector,
                                   id request,
                                   id options,
                                   id activation,
                                   id origin,
                                   id result) {
    MFWorkspaceEmit(selector, @"generic", @"will-handle", request, options,
                    activation, origin, result);
    MFWorkspaceOriginalGeneric(receiver, selector, request, options,
                               activation, origin, result);
    MFWorkspaceEmit(selector, @"generic", @"returned", request, options,
                    activation, origin, result);
}

static void MFWorkspaceHookTrusted(id receiver,
                                   SEL selector,
                                   id application,
                                   id options,
                                   id activation,
                                   id origin,
                                   id result) {
    MFWorkspaceEmit(selector, @"trusted", @"will-handle", application, options,
                    activation, origin, result);
    MFWorkspaceOriginalTrusted(receiver, selector, application, options,
                               activation, origin, result);
    MFWorkspaceEmit(selector, @"trusted", @"returned", application, options,
                    activation, origin, result);
}

static void MFWorkspaceHookUntrusted(id receiver,
                                     SEL selector,
                                     id application,
                                     id options,
                                     id activation,
                                     id origin,
                                     id result) {
    MFWorkspaceEmit(selector, @"untrusted", @"will-handle", application, options,
                    activation, origin, result);
    MFWorkspaceOriginalUntrusted(receiver, selector, application, options,
                                 activation, origin, result);
    MFWorkspaceEmit(selector, @"untrusted", @"returned", application,
                    options, activation, origin, result);
}

@implementation MFWorkspaceRouteObserver

+ (instancetype)sharedObserver {
    static MFWorkspaceRouteObserver *observer = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        observer = [self new];
        observer.hookContracts = @{};
        observer.lastObservation = @{};
        observer.observationHistory = [NSMutableArray array];
        observer.lastObserverExceptionName = @"";
        MFWorkspaceObserverInstance = observer;
    });
    return observer;
}

- (void)installHooks {
    @synchronized (self) {
        if (self.hooksInstalled) {
            return;
        }
        MFWorkspaceObserverInstance = self;
        Class workspaceClass = NSClassFromString(@"SBMainWorkspace");
        NSArray<NSDictionary<NSString *, id> *> *routes = @[
            @{@"name": @"generic", @"selector":
                @"_handleOpenApplicationRequest:options:activationSettings:origin:withResult:"},
            @{@"name": @"trusted", @"selector":
                @"_handleTrustedOpenRequestForApplication:options:activationSettings:origin:withResult:"},
            @{@"name": @"untrusted", @"selector":
                @"_handleUntrustedOpenRequestForApplication:options:activationSettings:origin:withResult:"}
        ];
        NSMutableDictionary<NSString *, id> *contracts =
            [NSMutableDictionary dictionary];
        for (NSDictionary<NSString *, id> *route in routes) {
            NSString *name = route[@"name"];
            NSString *selectorName = route[@"selector"];
            SEL selector = NSSelectorFromString(selectorName);
            Method method = workspaceClass == Nil ? NULL :
                class_getInstanceMethod(workspaceClass, selector);
            BOOL safe = MFWorkspaceOpenRouteContract(method);
            IMP replacement = NULL;
            MFWorkspaceOpenRouteImplementation *original = NULL;
            if ([name isEqualToString:@"generic"]) {
                replacement = (IMP)MFWorkspaceHookGeneric;
                original = &MFWorkspaceOriginalGeneric;
            } else if ([name isEqualToString:@"trusted"]) {
                replacement = (IMP)MFWorkspaceHookTrusted;
                original = &MFWorkspaceOriginalTrusted;
            } else {
                replacement = (IMP)MFWorkspaceHookUntrusted;
                original = &MFWorkspaceOriginalUntrusted;
            }
            if (safe && original != NULL) {
                *original = (MFWorkspaceOpenRouteImplementation)
                    method_getImplementation(method);
                MSHookMessageEx(workspaceClass, selector, replacement,
                                (IMP *)original);
            }
            contracts[name] = @{
                @"selector": selectorName,
                @"types": MFWorkspaceMethodTypes(method),
                @"contractComplete": @(safe),
                @"installed": @(safe && original != NULL &&
                    *original != NULL),
                @"observerOnly": @YES
            };
        }
        self.hookContracts = [contracts copy];
        self.hooksInstalled =
            MFWorkspaceOriginalGeneric != NULL ||
            MFWorkspaceOriginalTrusted != NULL ||
            MFWorkspaceOriginalUntrusted != NULL;
    }
}

- (void)recordSelector:(SEL)selector
                 route:(NSString *)route
                 stage:(NSString *)stage
               request:(id)request
               options:(id)options
            activation:(id)activation
                origin:(id)origin
                result:(id)result {
    id payload = nil;
    NSString *sourceResolution = @"";
    NSString *sourceBundleIdentifier =
        MFWorkspaceSourceBundleIdentifier(options, origin,
                                          &payload, &sourceResolution);
    NSDictionary<NSString *, id> *snapshot = @{
        @"capturedAt": [NSDate date],
        @"selector": NSStringFromSelector(selector) ?: @"",
        @"route": route ?: @"",
        @"stage": stage ?: @"",
        @"request": MFWorkspaceObjectSnapshot(request),
        @"options": MFWorkspaceObjectSnapshot(options),
        @"payloadOptions": MFWorkspaceObjectSnapshot(payload),
        @"activation": MFWorkspaceObjectSnapshot(activation),
        @"origin": MFWorkspaceObjectSnapshot(origin),
        @"result": MFWorkspaceObjectSnapshot(result),
        @"targetBundleIdentifier":
            MFWorkspaceTargetBundleIdentifier(request),
        @"sourceBundleIdentifier": sourceBundleIdentifier ?: @"",
        @"sourceResolution": sourceResolution ?: @"",
        @"observerOnly": @YES,
        @"argumentsMutated": @NO,
        @"methodReturnIsCompletion": @NO,
        @"opensApplication": @NO
    };
    [[MFSceneOrientationAuthorityProbe sharedProbe]
        observeWorkspaceRoute:route
                         stage:stage
        targetBundleIdentifier:
            MFWorkspaceTargetBundleIdentifier(request)
                       request:request
                       options:options
                    activation:activation
                        origin:origin
                        result:result];
    MFWorkspaceRouteObservationBlock callback = nil;
    @synchronized (self) {
        self.lastObservation = snapshot;
        self.observationCount += 1;
        [self.observationHistory addObject:snapshot];
        while (self.observationHistory.count > 40) {
            [self.observationHistory removeObjectAtIndex:0];
        }
        callback = [self.observerBlock copy];
    }
    if (callback != nil) {
        @try {
            callback(snapshot);
        } @catch (NSException *exception) {
            @synchronized (self) {
                self.lastObserverExceptionName = exception.name ?: @"";
            }
        }
    }
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    @synchronized (self) {
        return @{
            @"workspaceClass": NSClassFromString(@"SBMainWorkspace") == Nil
                ? @"" : @"SBMainWorkspace",
            @"hooksInstalled": @(self.hooksInstalled),
            @"hookContracts": self.hookContracts ?: @{},
            @"observationCount": @(self.observationCount),
            @"lastObservation": self.lastObservation ?: @{},
            @"observationHistory":
                [self.observationHistory copy] ?: @[],
            @"callbackConfigured": @(self.observerBlock != nil),
            @"lastObserverExceptionName":
                self.lastObserverExceptionName ?: @"",
            @"observerOnly": @YES,
            @"mutatesActivationSettings": @NO,
            @"decidesCompletion": @NO,
            @"opensApplication": @NO
        };
    }
}

@end
