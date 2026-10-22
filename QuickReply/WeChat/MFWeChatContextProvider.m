#import "MFWeChatContextProvider.h"
#import "../../Runtime/MFVerboseLogging.h"

#import "../Shared/MFABICapabilityResolver.h"
#import "MFWeChatDisplayCapabilityRegistry.h"

#import <objc/message.h>
#import <objc/runtime.h>
#include <string.h>

typedef id _Nullable (*MFWeChatContextGetterIMP)(id, SEL);

@interface MFWeChatContextProviderResult ()
@property (nonatomic, assign, readwrite) BOOL ready;
@property (nonatomic, strong, nullable, readwrite) id context;
@property (nonatomic, copy, readwrite) NSString *route;
@property (nonatomic, copy, readwrite) NSString *selectorName;
@property (nonatomic, copy, readwrite) NSString *reason;
@end

@implementation MFWeChatContextProviderResult

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _route = @"none";
        _selectorName = @"";
        _reason = @"unavailable";
    }
    return self;
}

@end

static MFWeChatContextProviderResult *MFWeChatContextFailure(
    NSString *reason
) {
    MFWeChatContextProviderResult *result =
        [MFWeChatContextProviderResult new];
    result.reason = reason ?: @"unavailable";
    return result;
}

static MFWeChatContextProviderResult *MFWeChatContextSuccess(
    id context,
    NSString *route,
    NSString *selectorName
) {
    MFWeChatContextProviderResult *result =
        [MFWeChatContextProviderResult new];
    result.ready = YES;
    result.context = context;
    result.route = route ?: @"unknown";
    result.selectorName = selectorName ?: @"";
    result.reason = @"admitted";
    NSLog(@"[MeiFlow] quick-reply-context-provider event=resolved ready=1 route=%@ selector=%@ reason=admitted metadataOnly=0 privateInvocation=1 returnedObjectRead=1 identityLogged=0 contentCaptured=0",
          result.route, result.selectorName);
    return result;
}

static BOOL MFWeChatContextIsExact(id object, Class contextClass) {
    return object != nil && contextClass != Nil &&
        object_getClass(object) == contextClass;
}

static BOOL MFWeChatContextIsUserContext(id context, Class contextClass) {
    if (!MFWeChatContextIsExact(context, contextClass)) {
        return NO;
    }
    SEL selector = NSSelectorFromString(@"isUserContext");
    Method method = class_getInstanceMethod(contextClass, selector);
    if (method == NULL || method_getNumberOfArguments(method) != 2 ||
        strcmp(method_getTypeEncoding(method), "B16@0:8") != 0) {
        return NO;
    }
    IMP direct = method_getImplementation(method);
    IMP dispatch = class_getMethodImplementation(contextClass, selector);
    if (direct == NULL || dispatch != direct) {
        return NO;
    }
    @try {
        return ((BOOL (*)(id, SEL))(void *)direct)(context, selector);
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static NSDictionary<NSString *, id> *MFWeChatResolveProviderCapability(
    NSString *className,
    NSString *selectorName,
    BOOL classMethod,
    NSString *ownerName,
    NSString *types,
    NSUInteger arguments,
    IMP *implementationOut
) {
    NSDictionary<NSString *, id> *decision = MFABICapabilityResolve(
        className, selectorName, classMethod, ownerName, types, arguments,
        @"WeChat", MFABICapabilityImagePolicyExact, nil, implementationOut);
    MFVerboseLog(@"[MeiFlow] quick-reply-context-provider event=capability class=%@ selector=%@ classMethod=%d admitted=%d reason=%@ owner=%@ types=%@ image=%@ metadataOnly=1 privateInvocation=0 returnedObjectRead=0 identityLogged=0 contentCaptured=0",
          className, selectorName, classMethod,
          [decision[@"admitted"] boolValue], decision[@"reason"] ?: @"",
          decision[@"directOwner"] ?: @"", decision[@"types"] ?: @"",
          decision[@"image"] ?: @"");
    return decision;
}

static MFWeChatContextProviderResult *MFWeChatTryContextGetter(
    IMP implementation,
    id receiver,
    SEL selector,
    Class contextClass,
    NSString *route,
    NSString *selectorName,
    BOOL requireUserContext
) {
    if (implementation == NULL || receiver == nil || selector == NULL) {
        return MFWeChatContextFailure(@"implementation-or-receiver-unavailable");
    }
    @try {
        id context = ((MFWeChatContextGetterIMP)(void *)implementation)(
            receiver, selector);
        if (!MFWeChatContextIsExact(context, contextClass)) {
            return MFWeChatContextFailure(@"returned-context-class-mismatch");
        }
        if (requireUserContext &&
            !MFWeChatContextIsUserContext(context, contextClass)) {
            return MFWeChatContextFailure(@"returned-context-not-user");
        }
        return MFWeChatContextSuccess(context, route, selectorName);
    } @catch (__unused NSException *exception) {
        return MFWeChatContextFailure(@"getter-exception");
    }
}

static MFWeChatContextProviderResult *MFWeChatTryClassContextGetter(
    Class contextClass,
    NSString *selectorName,
    NSString *route
) {
    IMP implementation = NULL;
    NSDictionary *decision = MFWeChatResolveProviderCapability(
        @"MMContext", selectorName, YES, @"MMContext", @"@16@0:8", 2,
        &implementation);
    if (![decision[@"admitted"] boolValue]) {
        return MFWeChatContextFailure([NSString stringWithFormat:
            @"%@:%@", selectorName, decision[@"reason"] ?: @"rejected"]);
    }
    SEL selector = NSSelectorFromString(selectorName);
    return MFWeChatTryContextGetter(
        implementation, contextClass, selector, contextClass, route,
        selectorName, YES);
}

static MFWeChatContextProviderResult *MFWeChatTryManagerContext(
    Class contextClass,
    Class managerClass
) {
    IMP defaultManagerImplementation = NULL;
    NSDictionary *managerDecision = MFWeChatResolveProviderCapability(
        @"MMContextManager", @"defaultManager", YES,
        @"MMContextManager", @"@16@0:8", 2,
        &defaultManagerImplementation);
    if (![managerDecision[@"admitted"] boolValue]) {
        return MFWeChatContextFailure([NSString stringWithFormat:
            @"defaultManager:%@", managerDecision[@"reason"] ?: @"rejected"]);
    }

    id manager = nil;
    @try {
        manager = ((MFWeChatContextGetterIMP)(void *)
            defaultManagerImplementation)(managerClass,
                                           NSSelectorFromString(@"defaultManager"));
    } @catch (__unused NSException *exception) {
        return MFWeChatContextFailure(@"default-manager-exception");
    }
    if (manager == nil || object_getClass(manager) != managerClass) {
        return MFWeChatContextFailure(@"default-manager-class-mismatch");
    }

    IMP activeImplementation = NULL;
    NSDictionary *activeDecision = MFWeChatResolveProviderCapability(
        @"MMContextManager", @"activeUserContext", NO,
        @"MMContextManager", @"@16@0:8", 2, &activeImplementation);
    if ([activeDecision[@"admitted"] boolValue]) {
        MFWeChatContextProviderResult *result = MFWeChatTryContextGetter(
            activeImplementation, manager,
            NSSelectorFromString(@"activeUserContext"), contextClass,
            @"context-manager-active-user", @"activeUserContext", YES);
        if (result.ready) {
            return result;
        }
    }

    IMP allContextsImplementation = NULL;
    NSDictionary *allDecision = MFWeChatResolveProviderCapability(
        @"MMContextManager", @"allContexts", NO,
        @"MMContextManager", @"@16@0:8", 2, &allContextsImplementation);
    if (![allDecision[@"admitted"] boolValue]) {
        return MFWeChatContextFailure([NSString stringWithFormat:
            @"manager-context-unavailable:%@",
            activeDecision[@"reason"] ?: @"rejected"]);
    }

    @try {
        id contexts = ((MFWeChatContextGetterIMP)(void *)
            allContextsImplementation)(manager,
                                       NSSelectorFromString(@"allContexts"));
        if (![contexts isKindOfClass:NSArray.class]) {
            return MFWeChatContextFailure(@"all-contexts-result-mismatch");
        }
        NSUInteger limit = MIN([contexts count], (NSUInteger)8);
        for (NSUInteger index = 0; index < limit; index += 1) {
            id context = contexts[index];
            if (MFWeChatContextIsUserContext(context, contextClass)) {
                return MFWeChatContextSuccess(
                    context, @"context-manager-all-contexts", @"allContexts");
            }
        }
    } @catch (__unused NSException *exception) {
        return MFWeChatContextFailure(@"all-contexts-exception");
    }
    return MFWeChatContextFailure(@"all-contexts-no-user-context");
}

MFWeChatContextProviderResult *MFWeChatResolveContextProvider(
    MFWeChatDisplayCapabilityRegistry *capabilities
) {
    if (!NSThread.isMainThread) {
        return MFWeChatContextFailure(@"wrong-execution-context");
    }
    Class serviceCenterClass = NSClassFromString(@"MMServiceCenter");
    Class contextClass = NSClassFromString(@"MMContext");
    Class managerClass = NSClassFromString(@"MMContextManager");
    if (serviceCenterClass == Nil || contextClass == Nil ||
        managerClass == Nil) {
        return MFWeChatContextFailure(@"context-class-unavailable");
    }

    IMP legacyImplementation = [capabilities
        implementationForCapability:MFWeChatDisplayCapabilityDefaultCenter];
    if (legacyImplementation != NULL) {
        MFWeChatContextProviderResult *legacy = MFWeChatTryContextGetter(
            legacyImplementation, serviceCenterClass,
            NSSelectorFromString(@"defaultCenter"), contextClass,
            @"legacy-default-center", @"defaultCenter", NO);
        if (legacy.ready) {
            return legacy;
        }
    }

    MFWeChatContextProviderResult *active = MFWeChatTryClassContextGetter(
        contextClass, @"activeUserContext", @"context-active-user");
    if (active.ready) {
        return active;
    }
    MFWeChatContextProviderResult *current = MFWeChatTryClassContextGetter(
        contextClass, @"currentContext", @"context-current");
    if (current.ready) {
        return current;
    }

    MFWeChatContextProviderResult *manager = MFWeChatTryManagerContext(
        contextClass, managerClass);
    if (manager.ready) {
        return manager;
    }

    MFWeChatContextProviderResult *root = MFWeChatTryClassContextGetter(
        contextClass, @"rootContext", @"context-root");
    if (root.ready) {
        return root;
    }
    MFWeChatContextProviderResult *last = MFWeChatTryClassContextGetter(
        contextClass, @"lastContext", @"context-last");
    if (last.ready) {
        return last;
    }

    MFWeChatContextProviderResult *failure = MFWeChatContextFailure(
        @"all-context-providers-rejected");
    NSLog(@"[MeiFlow] quick-reply-context-provider event=resolved ready=0 route=%@ selector=%@ reason=%@ metadataOnly=0 privateInvocation=0 returnedObjectRead=0 identityLogged=0 contentCaptured=0",
          failure.route, failure.selectorName, failure.reason);
    return failure;
}
