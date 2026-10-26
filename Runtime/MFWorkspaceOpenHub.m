#import "MFWorkspaceOpenHub.h"
#import "MFPrivateABI.h"

#import <objc/message.h>

typedef void (*MFWorkspaceOpenRouteImplementation)(id, SEL, id, id, id, id, id);

static MFWorkspaceOpenRouteImplementation MFWorkspaceHubOriginalGeneric = NULL;
static MFWorkspaceOpenRouteImplementation MFWorkspaceHubOriginalTrusted = NULL;
static MFWorkspaceOpenRouteImplementation MFWorkspaceHubOriginalUntrusted = NULL;

static NSString *const MFWorkspaceHubGenericSelector =
    @"_handleOpenApplicationRequest:options:activationSettings:origin:withResult:";
static NSString *const MFWorkspaceHubTrustedSelector =
    @"_handleTrustedOpenRequestForApplication:options:activationSettings:origin:withResult:";
static NSString *const MFWorkspaceHubUntrustedSelector =
    @"_handleUntrustedOpenRequestForApplication:options:activationSettings:origin:withResult:";

@interface MFWorkspaceOpenHub ()
@property (nonatomic, copy, readwrite) NSDictionary<NSString *, NSDictionary<NSString *, id> *> *contracts;
@property (nonatomic, assign, readwrite) BOOL hooksInstalled;
@property (nonatomic, strong) NSMutableArray<id<MFWorkspaceOpenSubscriber>> *subscribers;
@property (nonatomic, assign) BOOL installAttempted;
@end

static char MFWorkspaceHubUnqualifiedType(const char *types) {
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

// The chain: the last subscriber is the outermost; index -1 is the native route.
static void MFWorkspaceHubInvoke(NSArray<id<MFWorkspaceOpenSubscriber>> *subscribers,
                                 NSInteger index,
                                 NSString *route,
                                 SEL selector,
                                 id receiver,
                                 id request,
                                 id options,
                                 id settings,
                                 id origin,
                                 id result,
                                 MFWorkspaceOpenRouteImplementation original) {
    if (index < 0) {
        if (original != NULL) {
            original(receiver, selector, request, options, settings, origin, result);
        }
        return;
    }
    __block BOOL continued = NO;
    [subscribers[(NSUInteger)index] workspaceOpenRoute:route
                                              selector:selector
                                              receiver:receiver
                                               request:request
                                               options:options
                                    activationSettings:settings
                                                origin:origin
                                                result:result
                                                  next:^{
        if (continued) {
            return;
        }
        continued = YES;
        MFWorkspaceHubInvoke(subscribers, index - 1, route, selector, receiver,
                             request, options, settings, origin, result, original);
    }];
    if (!continued) {
        // A subscriber that did not continue must not swallow the native route.
        continued = YES;
        MFWorkspaceHubInvoke(subscribers, index - 1, route, selector, receiver,
                             request, options, settings, origin, result, original);
    }
}

static void MFWorkspaceHubDispatch(NSString *route,
                                   MFWorkspaceOpenRouteImplementation original,
                                   id receiver, SEL selector, id request, id options,
                                   id settings, id origin, id result) {
    NSArray<id<MFWorkspaceOpenSubscriber>> *subscribers = nil;
    MFWorkspaceOpenHub *hub = [MFWorkspaceOpenHub sharedHub];
    @synchronized (hub) {
        subscribers = [hub.subscribers copy];
    }
    MFWorkspaceHubInvoke(subscribers, (NSInteger)subscribers.count - 1, route, selector,
                         receiver, request, options, settings, origin, result, original);
}

static void MFWorkspaceHubGeneric(id receiver, SEL selector, id request, id options,
                                  id settings, id origin, id result) {
    MFWorkspaceHubDispatch(@"generic", MFWorkspaceHubOriginalGeneric, receiver, selector,
                           request, options, settings, origin, result);
}

static void MFWorkspaceHubTrusted(id receiver, SEL selector, id application, id options,
                                  id settings, id origin, id result) {
    MFWorkspaceHubDispatch(@"trusted", MFWorkspaceHubOriginalTrusted, receiver, selector,
                           application, options, settings, origin, result);
}

static void MFWorkspaceHubUntrusted(id receiver, SEL selector, id application, id options,
                                    id settings, id origin, id result) {
    MFWorkspaceHubDispatch(@"untrusted", MFWorkspaceHubOriginalUntrusted, receiver, selector,
                           application, options, settings, origin, result);
}

@implementation MFWorkspaceOpenHub

+ (instancetype)sharedHub {
    static MFWorkspaceOpenHub *hub = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        hub = [self new];
        hub.subscribers = [NSMutableArray array];
        hub.contracts = @{};
    });
    return hub;
}

+ (NSString *)routeNameForSelector:(SEL)selector {
    NSString *name = selector == NULL ? @"" : NSStringFromSelector(selector);
    if ([name isEqualToString:MFWorkspaceHubGenericSelector]) return @"generic";
    if ([name isEqualToString:MFWorkspaceHubTrustedSelector]) return @"trusted";
    if ([name isEqualToString:MFWorkspaceHubUntrustedSelector]) return @"untrusted";
    return nil;
}

+ (BOOL)routeContractForMethod:(Method)method {
    if (method == NULL || method_getNumberOfArguments(method) != 7) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    BOOL safe = MFWorkspaceHubUnqualifiedType(returnType) == 'v';
    free(returnType);
    for (unsigned int index = 2; safe && index < 7; index += 1) {
        char *argumentType = method_copyArgumentType(method, index);
        safe = MFWorkspaceHubUnqualifiedType(argumentType) == '@';
        free(argumentType);
    }
    return safe;
}

+ (NSString *)methodTypes:(Method)method {
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : [NSString stringWithUTF8String:types];
}

- (void)installIfNeeded {
    if (self.installAttempted) {
        return;
    }
    self.installAttempted = YES;
    Class workspaceClass = NSClassFromString(@"SBMainWorkspace");
    NSArray<NSArray *> *routes = @[
        @[@"generic", MFWorkspaceHubGenericSelector, [NSValue valueWithPointer:(void *)MFWorkspaceHubGeneric], [NSValue valueWithPointer:&MFWorkspaceHubOriginalGeneric]],
        @[@"trusted", MFWorkspaceHubTrustedSelector, [NSValue valueWithPointer:(void *)MFWorkspaceHubTrusted], [NSValue valueWithPointer:&MFWorkspaceHubOriginalTrusted]],
        @[@"untrusted", MFWorkspaceHubUntrustedSelector, [NSValue valueWithPointer:(void *)MFWorkspaceHubUntrusted], [NSValue valueWithPointer:&MFWorkspaceHubOriginalUntrusted]],
    ];
    NSMutableDictionary *contracts = [NSMutableDictionary dictionary];
    BOOL anyInstalled = NO;
    for (NSArray *route in routes) {
        NSString *name = route[0];
        NSString *selectorName = route[1];
        SEL selector = NSSelectorFromString(selectorName);
        Method method = workspaceClass == Nil ? NULL : class_getInstanceMethod(workspaceClass, selector);
        BOOL safe = [MFWorkspaceOpenHub routeContractForMethod:method];
        IMP replacement = (IMP)[route[2] pointerValue];
        MFWorkspaceOpenRouteImplementation *original = (MFWorkspaceOpenRouteImplementation *)[route[3] pointerValue];
        if (safe) {
            *original = (MFWorkspaceOpenRouteImplementation)method_getImplementation(method);
            MFPrivateABIInstallHook(@"workspace-open-hub", workspaceClass, selector, replacement, (IMP *)original);
        }
        BOOL installed = safe && *original != NULL;
        anyInstalled = anyInstalled || installed;
        contracts[name] = @{
            @"selector": selectorName,
            @"types": [MFWorkspaceOpenHub methodTypes:method],
            @"contractComplete": @(safe),
            @"installed": @(installed)
        };
    }
    self.contracts = [contracts copy];
    self.hooksInstalled = anyInstalled;
    NSLog(@"[MeiFlow] workspace-open-hub event=hooks-installed installed=%d contracts=%@", anyInstalled, contracts);
}

- (void)addSubscriber:(id<MFWorkspaceOpenSubscriber>)subscriber {
    if (subscriber == nil) {
        return;
    }
    @synchronized (self) {
        if (![self.subscribers containsObject:subscriber]) {
            [self.subscribers addObject:subscriber];
        }
        [self installIfNeeded];
    }
}

@end
