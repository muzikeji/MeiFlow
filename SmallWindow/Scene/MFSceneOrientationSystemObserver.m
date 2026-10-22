#import "MFSceneOrientationSystemObserver.h"
#import "../../Runtime/MFPrivateABI.h"
#import "MFSmallWindowEnvironment.h"
#import "../../Runtime/MFVerboseLogging.h"
#import <objc/runtime.h>
#import <substrate.h>
#import <dlfcn.h>
#import <math.h>
#import <string.h>

static BOOL MFSystemOrientationStarted;
static BOOL MFSystemOrientationReading;
static NSUInteger MFSystemOrientationEmitted;
static NSUInteger MFSystemOrientationAttempts;
static NSTimeInterval MFSystemOrientationWindowStart;
static NSMutableDictionary<NSString *, id> *MFSystemOrientationContracts;
static NSMapTable<id, NSDictionary *> *MFSystemOrientationLastFacts;
static NSDictionary *MFSystemOrientationHookContracts;

static const char *MFSystemOrientationType(const char *type) {
    if (type == NULL) return "";
    while (*type != '\0' && strchr("rnNoORV", *type) != NULL) type++;
    return type;
}

static NSString *MFSystemOrientationToken(id object) {
    return object == nil ? @"" : [NSString stringWithFormat:@"%p", (__bridge void *)object];
}

static NSDictionary *MFSystemOrientationMethodContract(Method method) {
    if (method == NULL) return @{ @"available": @NO };
    Dl_info info = {0};
    IMP implementation = method_getImplementation(method);
    dladdr((const void *)implementation, &info);
    const char *types = method_getTypeEncoding(method);
    return @{
        @"available": @YES,
        @"types": types == NULL ? @"" : [NSString stringWithUTF8String:types],
        @"image": info.dli_fname == NULL ? @"" : [NSString stringWithUTF8String:info.dli_fname],
        @"implementation": [NSString stringWithFormat:@"%p", implementation]
    };
}

// Only known zero-argument getters with a matching return ABI are invoked.
// Missing, incompatible, throwing and non-finite values remain unavailable.
static id MFSystemOrientationRead(id object, NSString *name, char expected) {
    if (object == nil) return nil;
    SEL selector = NSSelectorFromString(name);
    Method method = class_getInstanceMethod([object class], selector);
    NSString *key = [NSString stringWithFormat:@"%@.%@", NSStringFromClass([object class]), name];
    if (MFSystemOrientationContracts == nil) MFSystemOrientationContracts = [NSMutableDictionary dictionary];
    if (MFSystemOrientationContracts[key] == nil && MFSystemOrientationContracts.count < 96) {
        NSDictionary *contract = MFSystemOrientationMethodContract(method);
        MFSystemOrientationContracts[key] = contract;
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=system-orientation-getter-v286 method=%@ types=%@ image=%@ imp=%@ available=%@ readOnly=1",
              key, contract[@"types"] ?: @"", contract[@"image"] ?: @"",
              contract[@"implementation"] ?: @"", contract[@"available"]);
    }
    if (method == NULL || method_getNumberOfArguments(method) != 2) return nil;
    NSMethodSignature *signature = [NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
    const char *type = MFSystemOrientationType(signature.methodReturnType);
    BOOL matches = type[0] == expected ||
        (expected == 'q' && (type[0] == 'i' || type[0] == 'l')) ||
        (expected == 'B' && type[0] == 'c');
    if (!matches) return nil;
    @try {
        NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
        invocation.target = object;
        invocation.selector = selector;
        [invocation invoke];
        if (expected == '@') {
            __unsafe_unretained id value = nil;
            [invocation getReturnValue:&value];
            return value;
        }
        if (expected == 'd') {
            double value = 0;
            [invocation getReturnValue:&value];
            return isfinite(value) ? @(value) : nil;
        }
        if (signature.methodReturnLength > sizeof(uint64_t)) return nil;
        uint64_t value = 0;
        [invocation getReturnValue:&value];
        if (expected == 'B') return @(value != 0);
        if (expected == 'Q') return @(value);
        if (type[0] == 'i') return @((int32_t)value);
        return @((int64_t)value);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static id MFSystemOrientationString(id object, NSString *name) {
    id value = MFSystemOrientationRead(object, name, '@');
    if (![value isKindOfClass:NSString.class]) return NSNull.null;
    return [value length] <= 160 ? value : [value substringToIndex:160];
}

static NSDictionary *MFSystemOrientationFacts(id delegate, id expectedScene, id mainScene) {
    id scene = MFSystemOrientationRead(delegate, @"scene", '@');
    if (scene == nil || (expectedScene != nil && scene != expectedScene)) return nil;
    id handle = MFSystemOrientationRead(delegate, @"sceneHandle", '@');
    id process = MFSystemOrientationRead(scene, @"clientProcess", '@');
    id client = MFSystemOrientationRead(scene, @"clientSettings", '@');
    id settings = MFSystemOrientationRead(scene, @"settings", '@');
    id participant = MFSystemOrientationRead(delegate, @"participant", '@');
    id resolutionPolicy = MFSystemOrientationRead(participant, @"orientationResolutionPolicyInfo", '@');
    id preferences = MFSystemOrientationRead(participant, @"orientationPreferences", '@');
    id participantSettings = MFSystemOrientationRead(participant, @"currentSettings", '@');
    id orientationSettings = MFSystemOrientationRead(participantSettings, @"orientationSettings", '@');
    id arbiter = MFSystemOrientationRead(delegate, @"arbiter", '@');
    id mainArbiter = MFSystemOrientationRead(mainScene, @"traitsArbiter", '@');
    // These are parallel facts, not a merged global direction or a claim that
    // the most recently active participant owns the underlying workspace.
    return @{
        @"delegate": MFSystemOrientationToken(delegate),
        @"scene": MFSystemOrientationToken(scene),
        @"sceneID": MFSystemOrientationString(scene, @"identifier"),
        @"handle": MFSystemOrientationToken(handle),
        @"process": MFSystemOrientationToken(process),
        @"pid": MFSystemOrientationRead(process, @"pid", 'q') ?: NSNull.null,
        @"bundle": MFSystemOrientationString(process, @"bundleIdentifier"),
        @"active": MFSystemOrientationRead(scene, @"isActive", 'B') ?: NSNull.null,
        @"clientMask": MFSystemOrientationRead(client, @"supportedInterfaceOrientations", 'Q') ?: NSNull.null,
        @"clientPreferred": MFSystemOrientationRead(client, @"preferredInterfaceOrientation", 'q') ?: NSNull.null,
        @"sceneOrientation": MFSystemOrientationRead(settings, @"interfaceOrientation", 'q') ?: NSNull.null,
        @"mode": MFSystemOrientationRead(settings, @"interfaceOrientationMode", 'q') ?: NSNull.null,
        @"hostAngle": MFSystemOrientationRead(settings, @"angleFromHostReferenceUprightDirection", 'd') ?: NSNull.null,
        @"hostAngleMode": MFSystemOrientationRead(settings, @"hostReferenceAngleMode", 'Q') ?: NSNull.null,
        @"sceneResolver": MFSystemOrientationToken(MFSystemOrientationRead(settings, @"interfaceOrientationMapResolver", '@')),
        @"participant": MFSystemOrientationToken(participant),
        @"participantID": MFSystemOrientationString(participant, @"uniqueIdentifier"),
        @"role": MFSystemOrientationString(participant, @"role"),
        @"resolutionPolicy": MFSystemOrientationRead(resolutionPolicy, @"resolutionPolicy", 'q') ?: NSNull.null,
        @"associatedParticipantID": MFSystemOrientationString(resolutionPolicy, @"associatedParticipantUniqueIdentifier"),
        @"associatedParticipantRole": MFSystemOrientationString(resolutionPolicy, @"associatedParticipantRole"),
        @"forceResolution": MFSystemOrientationRead(resolutionPolicy, @"forceResolution", 'B') ?: NSNull.null,
        @"participantOrientation": MFSystemOrientationRead(participant, @"currentOrientation", 'q') ?: NSNull.null,
        @"participantMask": MFSystemOrientationRead(preferences, @"supportedOrientations", 'Q') ?: NSNull.null,
        @"participantPreferred": MFSystemOrientationRead(preferences, @"preferredOrientation", 'q') ?: NSNull.null,
        @"participantResolver": MFSystemOrientationToken(MFSystemOrientationRead(orientationSettings, @"orientationMapResolver", '@')),
        @"arbiter": MFSystemOrientationToken(arbiter),
        @"mainScene": MFSystemOrientationToken(mainScene),
        @"mainOrientation": MFSystemOrientationRead(mainScene, @"interfaceOrientation", 'q') ?: NSNull.null,
        @"mainArbiter": MFSystemOrientationToken(mainArbiter),
        @"sameArbiter": arbiter != nil && mainArbiter != nil ? @(arbiter == mainArbiter) : NSNull.null
    };
}

static void MFSystemOrientationObserve(id delegate, id scene, NSString *event, NSNumber *requestedMask) {
    // Evidence only: no decision reads these facts. Without verbose
    // diagnostics skip the ~20 private getter reads as well as the line (428).
    if (!NSThread.isMainThread || MFSystemOrientationReading || delegate == nil ||
        !MFVerboseLoggingEnabled()) return;
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    if (now - MFSystemOrientationWindowStart >= 60.0) {
        MFSystemOrientationWindowStart = now;
        MFSystemOrientationAttempts = 0;
    }
    // Bound the observation work itself, including getters, not only NSLog.
    if (MFSystemOrientationAttempts >= 120) return;
    MFSystemOrientationAttempts++;
    MFSystemOrientationReading = YES;
    @try {
        NSDictionary *facts = MFSystemOrientationFacts(delegate, scene, MFMainSpringBoardWindowScene());
        if (facts == nil) return;
        if (MFSystemOrientationLastFacts == nil) MFSystemOrientationLastFacts = [NSMapTable weakToStrongObjectsMapTable];
        if (requestedMask == nil && [[MFSystemOrientationLastFacts objectForKey:delegate] isEqual:facts]) return;
        if (MFSystemOrientationLastFacts.count >= 16 && [MFSystemOrientationLastFacts objectForKey:delegate] == nil) {
            [MFSystemOrientationLastFacts removeAllObjects];
        }
        [MFSystemOrientationLastFacts setObject:facts forKey:delegate];
        NSMutableDictionary *record = [facts mutableCopy];
        record[@"event"] = event;
        record[@"uptime"] = @(now);
        record[@"requestedMask"] = requestedMask ?: NSNull.null;
        record[@"sequence"] = @(++MFSystemOrientationEmitted);
        NSData *data = [NSJSONSerialization dataWithJSONObject:record options:NSJSONWritingSortedKeys error:nil];
        NSString *json = data == nil ? @"" : [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=system-orientation-facts-v286 facts=%@ readOnly=1 argumentsMutated=0 completionInferred=0", json);
    } @catch (__unused NSException *exception) {
        // An evidence read must not change the outcome of the native callback.
    } @finally {
        MFSystemOrientationReading = NO;
    }
}

typedef void (*MFSystemOrientationClientIMP)(id, SEL, id, id, id, id);
typedef void (*MFSystemOrientationActuateIMP)(id, SEL, id);
typedef void (*MFSystemOrientationRequestIMP)(id, SEL, unsigned long long, id __autoreleasing *);
static MFSystemOrientationClientIMP MFSystemOrientationOriginalClient;
static MFSystemOrientationActuateIMP MFSystemOrientationOriginalActuate;
static MFSystemOrientationRequestIMP MFSystemOrientationOriginalRequest;

static void MFSystemOrientationClientChanged(id receiver, SEL selector, id scene, id diff, id old, id context) {
    MFSystemOrientationOriginalClient(receiver, selector, scene, diff, old, context);
    MFSystemOrientationObserve(receiver, scene, @"client-settings-return", nil);
}
static void MFSystemOrientationActuated(id receiver, SEL selector, id context) {
    MFSystemOrientationOriginalActuate(receiver, selector, context);
    MFSystemOrientationObserve(receiver, nil, @"actuation-return", nil);
}
static void MFSystemOrientationRequested(id receiver, SEL selector, unsigned long long mask, id __autoreleasing *error) {
    // Bind the request before native code runs; a delegate may adopt another
    // Scene during the call, and its old mask must not be attributed to that Scene.
    BOOL canObserve = NSThread.isMainThread && !MFSystemOrientationReading;
    id delegate = canObserve ? MFSystemOrientationRead(receiver, @"traitsDelegate", '@') : nil;
    id scene = MFSystemOrientationRead(delegate, @"scene", '@');
    MFSystemOrientationOriginalRequest(receiver, selector, mask, error);
    if (scene != nil) MFSystemOrientationObserve(delegate, scene, @"request-return", @(mask));
}

static BOOL MFSystemOrientationHookABI(Method method, const char *arguments) {
    if (method == NULL || method_getNumberOfArguments(method) != strlen(arguments) + 2) return NO;
    NSMethodSignature *signature = [NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
    if (strcmp(MFSystemOrientationType(signature.methodReturnType), "v") != 0) return NO;
    for (NSUInteger index = 0; index < strlen(arguments); index++) {
        const char *type = MFSystemOrientationType([signature getArgumentTypeAtIndex:index + 2]);
        if (arguments[index] == '^') {
            if (strcmp(type, "^@") != 0) return NO;
        } else if (type[0] != arguments[index]) return NO;
    }
    return YES;
}

void MFSceneOrientationSystemObserverStart(void) {
    if (!NSThread.isMainThread || MFSystemOrientationStarted) return;
    MFSystemOrientationStarted = YES;
    struct {
        const char *className;
        const char *selector;
        const char *arguments;
        IMP replacement;
        IMP *original;
    } routes[] = {
        {"SBTraitsSceneParticipantDelegate", "scene:didUpdateClientSettingsWithDiff:oldClientSettings:transitionContext:", "@@@@", (IMP)MFSystemOrientationClientChanged, (IMP *)&MFSystemOrientationOriginalClient},
        {"SBTraitsSceneParticipantDelegate", "actuateOrientationSettingsWithContext:", "@", (IMP)MFSystemOrientationActuated, (IMP *)&MFSystemOrientationOriginalActuate},
        {"SBTraitsSceneOrientationRequestAssistant", "_startSceneOrientationRequestWithDesiredOrientations:error:", "Q^", (IMP)MFSystemOrientationRequested, (IMP *)&MFSystemOrientationOriginalRequest}
    };
    NSMutableDictionary *contracts = [NSMutableDictionary dictionary];
    for (NSUInteger i = 0; i < sizeof(routes) / sizeof(routes[0]); i++) {
        Class cls = objc_getClass(routes[i].className);
        SEL selector = sel_registerName(routes[i].selector);
        Method method = cls == Nil ? NULL : class_getInstanceMethod(cls, selector);
        NSMutableDictionary *contract = [MFSystemOrientationMethodContract(method) mutableCopy];
        BOOL safe = MFSystemOrientationHookABI(method, routes[i].arguments);
        if (safe) {
            *routes[i].original = method_getImplementation(method);
            MFPrivateABIInstallHook(@"scene-orientation-system-observer", cls, selector, routes[i].replacement, routes[i].original);
        }
        contract[@"installed"] = @(safe && *routes[i].original != NULL);
        contracts[NSStringFromSelector(selector)] = contract;
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=system-orientation-hook-v286 class=%s selector=%s installed=%@ types=%@ originalImage=%@ originalIMP=%@ readOnly=1",
              routes[i].className, routes[i].selector, contract[@"installed"],
              contract[@"types"] ?: @"", contract[@"image"] ?: @"", contract[@"implementation"] ?: @"");
    }
    MFSystemOrientationHookContracts = [contracts copy];
}

NSDictionary<NSString *, id> *MFSceneOrientationSystemObserverDiagnosticSnapshot(void) {
    return @{
        @"started": @(MFSystemOrientationStarted),
        @"emitted": @(MFSystemOrientationEmitted),
        @"attemptsInWindow": @(MFSystemOrientationAttempts),
        @"trackedDelegates": @(MFSystemOrientationLastFacts.count),
        @"hookContracts": MFSystemOrientationHookContracts ?: @{},
        @"readOnly": @YES
    };
}
