#import "MFWorkspaceRouteObserver.h"
#import "../../Runtime/MFPrivateABI.h"
#import "../../Runtime/MFWorkspaceOpenHub.h"

#import "MFSceneOrientationAuthorityProbe.h"

#import <objc/message.h>
#import <objc/runtime.h>
#import <substrate.h>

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

static BOOL MFWorkspaceObjectGetterContract(Method method) {
    return MFPrivateABIMethodReturns(method, "@#");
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

@interface MFWorkspaceRouteObserver () <MFWorkspaceOpenSubscriber>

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
        // Audit R5: the three open routes are hooked once by the Workspace open
        // hub; this observer is a subscriber. Its own typed contract is the
        // hub's, so a route the hub could not install is one it does not see.
        Class workspaceClass = NSClassFromString(@"SBMainWorkspace");
        NSArray<NSDictionary<NSString *, id> *> *routes = @[
            @{@"name": @"generic", @"selector":
                @"_handleOpenApplicationRequest:options:activationSettings:origin:withResult:"},
            @{@"name": @"trusted", @"selector":
                @"_handleTrustedOpenRequestForApplication:options:activationSettings:origin:withResult:"},
            @{@"name": @"untrusted", @"selector":
                @"_handleUntrustedOpenRequestForApplication:options:activationSettings:origin:withResult:"}
        ];
        MFWorkspaceOpenHub *hub = [MFWorkspaceOpenHub sharedHub];
        BOOL anySafe = NO;
        for (NSDictionary<NSString *, id> *route in routes) {
            SEL selector = NSSelectorFromString(route[@"selector"]);
            Method method = workspaceClass == Nil ? NULL :
                class_getInstanceMethod(workspaceClass, selector);
            anySafe = anySafe || [MFWorkspaceOpenHub routeContractForMethod:method];
        }
        if (anySafe) {
            [hub addSubscriber:self];
        }
        NSMutableDictionary<NSString *, id> *contracts =
            [NSMutableDictionary dictionary];
        BOOL anyInstalled = NO;
        for (NSDictionary<NSString *, id> *route in routes) {
            NSString *name = route[@"name"];
            NSString *selectorName = route[@"selector"];
            SEL selector = NSSelectorFromString(selectorName);
            Method method = workspaceClass == Nil ? NULL :
                class_getInstanceMethod(workspaceClass, selector);
            BOOL safe = [MFWorkspaceOpenHub routeContractForMethod:method];
            BOOL installed = safe && [hub.contracts[name][@"installed"] boolValue];
            anyInstalled = anyInstalled || installed;
            contracts[name] = @{
                @"selector": selectorName,
                @"types": [MFWorkspaceOpenHub methodTypes:method],
                @"contractComplete": @(safe),
                @"installed": @(installed),
                @"observerOnly": @YES
            };
        }
        self.hookContracts = [contracts copy];
        self.hooksInstalled = anyInstalled;
    }
}

// The subscriber side (audit R5): the observation before and after the native
// route, which must never change it.
- (void)workspaceOpenRoute:(NSString *)route
                  selector:(SEL)selector
                  receiver:(id)receiver
                   request:(id)request
                   options:(id)options
        activationSettings:(id)settings
                    origin:(id)origin
                    result:(id)result
                      next:(MFWorkspaceOpenContinuation)next {
    (void)receiver;
    @try {
        [self recordSelector:selector route:route stage:@"will-handle" request:request
                     options:options activation:settings origin:origin result:result];
    } @catch (__unused NSException *exception) {
        // Observation must never change the native Workspace route.
    }
    next();
    @try {
        [self recordSelector:selector route:route stage:@"returned" request:request
                     options:options activation:settings origin:origin result:result];
    } @catch (__unused NSException *exception) {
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
