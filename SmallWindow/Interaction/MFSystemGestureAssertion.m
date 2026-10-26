#import "MFSystemGestureAssertion.h"

#import "MFSystemGestureABI.h"
#import <objc/message.h>
#import <objc/runtime.h>

static NSString *const MFSystemGestureAcquireSelectorName =
    @"acquireSystemGestureDisableAssertionForReason:exceptSystemGestureTypes:";

@interface MFSystemGestureAssertion ()
@property (nonatomic, strong, readwrite, nullable) id assertion;
@property (nonatomic, assign, readwrite) NSUInteger generation;
@property (nonatomic, copy, readwrite) NSString *managerGetterTypes;
@property (nonatomic, copy, readwrite) NSString *acquireTypes;
@property (nonatomic, copy, readwrite) NSString *invalidateTypes;
@end

@implementation MFSystemGestureAssertion

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _managerGetterTypes = @"";
        _acquireTypes = @"";
        _invalidateTypes = @"";
        _exceptionName = @"";
    }
    return self;
}

- (id)acquireForReason:(NSString *)reason
                 route:(NSString **)routeOut
               details:(NSDictionary<NSString *, id> **)detailsOut {
    Class managerClass = NSClassFromString(@"SBSystemGestureManager");
    Method getter = class_getClassMethod(
        managerClass, NSSelectorFromString(@"mainDisplayManager"));
    self.managerGetterTypes = MFSystemGestureMethodTypes(getter);
    NSMutableDictionary<NSString *, id> *snapshot = [@{
        @"managerClass": managerClass == Nil ? @"" :
            NSStringFromClass(managerClass),
        @"mainDisplayManagerTypes": self.managerGetterTypes,
        @"reason": reason ?: @"",
        @"contractComplete": @NO,
        @"assertionReturned": @NO
    } mutableCopy];
    if (!MFSystemGestureObjectGetter(getter)) {
        if (routeOut != NULL) *routeOut = @"manager-getter-contract-unavailable";
        if (detailsOut != NULL) *detailsOut = [snapshot copy];
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        id manager = sendObject(
            managerClass, NSSelectorFromString(@"mainDisplayManager"));
        Method acquire = class_getInstanceMethod(
            [manager class], NSSelectorFromString(MFSystemGestureAcquireSelectorName));
        self.acquireTypes = MFSystemGestureMethodTypes(acquire);
        snapshot[@"managerInstanceClass"] = manager == nil ? @"" :
            NSStringFromClass([manager class]);
        snapshot[@"assertionAcquireTypes"] = self.acquireTypes;
        BOOL contractComplete = manager != nil &&
            MFSystemGestureTwoObjectObjectMethod(acquire);
        snapshot[@"contractComplete"] = @(contractComplete);
        if (!contractComplete) {
            if (routeOut != NULL) *routeOut = @"assertion-acquire-contract-unavailable";
            if (detailsOut != NULL) *detailsOut = [snapshot copy];
            return nil;
        }
        id (*sendTwoObjects)(id, SEL, id, id) = (void *)objc_msgSend;
        id assertion = sendTwoObjects(
            manager,
            NSSelectorFromString(MFSystemGestureAcquireSelectorName),
            reason ?: @"MeiFlowSystemGesture",
            [NSSet set]
        );
        snapshot[@"assertionReturned"] = @(assertion != nil);
        snapshot[@"assertionClass"] = assertion == nil ? @"" :
            NSStringFromClass([assertion class]);
        if (routeOut != NULL) {
            *routeOut = assertion == nil ? @"assertion-returned-nil" :
                @"system-gesture-assertion-acquired";
        }
        if (detailsOut != NULL) *detailsOut = [snapshot copy];
        return assertion;
    } @catch (NSException *exception) {
        self.exceptionName = exception.name ?: @"";
        snapshot[@"exceptionName"] = exception.name ?: @"";
        snapshot[@"exceptionReason"] = exception.reason ?: @"";
        if (routeOut != NULL) *routeOut = @"assertion-acquire-exception";
        if (detailsOut != NULL) *detailsOut = [snapshot copy];
        return nil;
    }
}

- (void)holdAssertion:(id)assertion {
    self.assertion = assertion;
}

- (BOOL)invalidateObject:(id)assertion route:(NSString **)routeOut {
    if (assertion == nil) {
        return YES;
    }
    Method invalidate = class_getInstanceMethod(
        [assertion class], NSSelectorFromString(@"invalidate"));
    self.invalidateTypes = MFSystemGestureMethodTypes(invalidate);
    if (!MFSystemGestureVoidNoArgumentMethod(invalidate)) {
        if (routeOut != NULL) *routeOut = @"assertion-invalidate-contract-unavailable";
        return NO;
    }
    @try {
        void (*sendVoid)(id, SEL) = (void *)objc_msgSend;
        sendVoid(assertion, NSSelectorFromString(@"invalidate"));
        if (routeOut != NULL) *routeOut = @"assertion-invalidated";
        return YES;
    } @catch (NSException *exception) {
        self.exceptionName = exception.name ?: @"";
        if (routeOut != NULL) *routeOut = @"assertion-invalidate-exception";
        return NO;
    }
}

- (BOOL)invalidateWithRoute:(NSString **)routeOut {
    return [self invalidateObject:self.assertion route:routeOut];
}

- (void)clearHandle {
    self.assertion = nil;
}

- (void)bumpGeneration {
    self.generation += 1;
}

- (void)scheduleWatchdogAfter:(NSTimeInterval)delay
                   generation:(NSUInteger)generation
                    assertion:(id)assertion
                        block:(void (^)(void))block {
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(delay * NSEC_PER_SEC)
    ), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self.generation != generation ||
            self.assertion != assertion) {
            return;
        }
        block();
    });
}

@end
