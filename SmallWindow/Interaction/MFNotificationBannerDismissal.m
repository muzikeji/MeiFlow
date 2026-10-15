#import "MFNotificationBannerDismissal.h"

#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#import <objc/runtime.h>

// Logged for the first few pull-downs of a SpringBoard session, in short lines
// so the relay keeps them. Names and type encodings only.
static NSUInteger const MFNotificationBannerDiagnosticCalls = 1;
static NSUInteger const MFNotificationBannerTransitionLogLimit = 40;
static NSUInteger const MFNotificationBannerLogChunk = 4;

static NSString * const MFBannerRevokeIdentificationSelector =
    @"revokePresentablesWithIdentification:reason:options:animated:userInfo:error:";
static NSString * const MFBannerRevokeRequestSelector =
    @"revokePresentableWithRequestIdentifier:reason:animated:userInfo:error:";

static BOOL MFBannerNameMatches(NSString *name, NSArray<NSString *> *keywords) {
    NSString *lowered = name.lowercaseString;
    for (NSString *keyword in keywords) {
        if ([lowered containsString:keyword]) return YES;
    }
    return NO;
}

static NSArray<NSString *> *MFBannerMethodNames(Class cls, BOOL meta,
                                                NSArray<NSString *> *keywords) {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (Class current = meta ? object_getClass(cls) : cls;
         current != Nil && names.count < 48; current = class_getSuperclass(current)) {
        NSString *currentName = NSStringFromClass(current);
        if ([currentName isEqualToString:@"NSObject"]) break;
        unsigned int count = 0;
        Method *methods = class_copyMethodList(current, &count);
        for (unsigned int index = 0; index < count && names.count < 48; index += 1) {
            NSString *name = NSStringFromSelector(method_getName(methods[index]));
            if (MFBannerNameMatches(name, keywords)) {
                const char *types = method_getTypeEncoding(methods[index]);
                [names addObject:[NSString stringWithFormat:@"%@%@[%s]",
                    meta ? @"+" : @"-", name, types ?: ""]];
            }
        }
        free(methods);
    }
    return names;
}

static NSArray<NSString *> *MFBannerIvarNames(Class cls) {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (Class current = cls; current != Nil && names.count < 40;
         current = class_getSuperclass(current)) {
        if ([NSStringFromClass(current) isEqualToString:@"NSObject"]) break;
        unsigned int count = 0;
        Ivar *ivars = class_copyIvarList(current, &count);
        for (unsigned int index = 0; index < count && names.count < 40; index += 1) {
            const char *name = ivar_getName(ivars[index]);
            const char *type = ivar_getTypeEncoding(ivars[index]);
            [names addObject:[NSString stringWithFormat:@"%s:%s",
                name ?: "?", type ?: "?"]];
        }
        free(ivars);
    }
    return names;
}

static void MFBannerLogChunks(NSString *label, NSArray<NSString *> *items) {
    NSUInteger parts = MAX((NSUInteger)1,
        (items.count + MFNotificationBannerLogChunk - 1) / MFNotificationBannerLogChunk);
    for (NSUInteger part = 0; part < parts; part += 1) {
        NSUInteger start = part * MFNotificationBannerLogChunk;
        NSArray *slice = start < items.count ?
            [items subarrayWithRange:NSMakeRange(start,
                MIN(MFNotificationBannerLogChunk, items.count - start))] : @[];
        NSLog(@"[MeiFlow] notification-banner-runtime label=%@ part=%lu/%lu items=%@",
              label, (unsigned long)part + 1, (unsigned long)parts,
              [slice componentsJoinedByString:@" | "]);
    }
}

static id MFBannerReadObject(id object, NSString *selectorName) {
    SEL selector = NSSelectorFromString(selectorName);
    Method method = object == nil ? NULL :
        class_getInstanceMethod([object class], selector);
    char returnType[4] = {0};
    if (method != NULL) method_getReturnType(method, returnType, sizeof(returnType));
    if (method == NULL || returnType[0] != '@' ||
        method_getNumberOfArguments(method) != 2) {
        return nil;
    }
    @try {
        return ((id (*)(id, SEL))(void *)objc_msgSend)(object, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

// The argument types of `selector` on `object`, from index 2, joined by ",".
static NSString *MFBannerArgumentTypes(id object, SEL selector) {
    Method method = object == nil ? NULL :
        class_getInstanceMethod([object class], selector);
    if (method == NULL) return nil;
    NSMutableArray<NSString *> *types = [NSMutableArray array];
    unsigned int count = method_getNumberOfArguments(method);
    for (unsigned int index = 2; index < count; index += 1) {
        char type[16] = {0};
        method_getArgumentType(method, index, type, sizeof(type));
        [types addObject:[NSString stringWithUTF8String:type]];
    }
    return [types componentsJoinedByString:@","];
}

// Object ivars of `owner` (and `owner` itself) that answer `selector`.
static id MFBannerFindResponder(id owner, SEL selector) {
    if ([owner respondsToSelector:selector]) return owner;
    for (Class current = [owner class]; current != Nil;
         current = class_getSuperclass(current)) {
        if ([NSStringFromClass(current) isEqualToString:@"NSObject"]) break;
        unsigned int count = 0;
        Ivar *ivars = class_copyIvarList(current, &count);
        id found = nil;
        for (unsigned int index = 0; index < count && found == nil; index += 1) {
            const char *type = ivar_getTypeEncoding(ivars[index]);
            const char *rawName = ivar_getName(ivars[index]);
            NSString *ivarName = rawName == NULL ? @"" :
                [NSString stringWithUTF8String:rawName].lowercaseString;
            // Only the banner plumbing, an object reference (not a block).
            if (type == NULL || type[0] != '@' || type[1] == '?' ||
                !MFBannerNameMatches(ivarName, @[@"banner", @"manager", @"source", @"presenter"])) {
                continue;
            }
            id value = object_getIvar(owner, ivars[index]);
            if (value != nil && [value respondsToSelector:selector]) found = value;
        }
        free(ivars);
        if (found != nil) return found;
    }
    return nil;
}

// BannerKit revoke of this banner's presentable. Runs only when every piece is
// present with the exact expected signature; reports what it found.
static BOOL MFBannerRevoke(id requestPresenter, id destination, NSString **route) {
    NSString *requester = MFBannerReadObject(requestPresenter, @"requesterIdentifier");
    NSString *requestIdentifier = MFBannerReadObject(requestPresenter, @"requestIdentifier");
    BOOL identified = [requester isKindOfClass:NSString.class] && requester.length > 0 &&
        [requestIdentifier isKindOfClass:NSString.class] && requestIdentifier.length > 0;

    SEL byIdentification = NSSelectorFromString(MFBannerRevokeIdentificationSelector);
    id manager = MFBannerFindResponder(destination, byIdentification);
    NSString *managerTypes = MFBannerArgumentTypes(manager, byIdentification);
    Class identificationClass = NSClassFromString(@"BNPresentableIdentification");
    SEL makeIdentification = NSSelectorFromString(
        @"identificationWithRequesterIdentifier:requestIdentifier:");
    if (identified && manager != nil &&
        [managerTypes isEqualToString:@"@,@,Q,B,@,^@"] &&
        [identificationClass respondsToSelector:makeIdentification]) {
        id identification = nil;
        @try {
            identification = ((id (*)(id, SEL, id, id))(void *)objc_msgSend)(
                identificationClass, makeIdentification, requester, requestIdentifier);
        } @catch (__unused NSException *exception) {
            identification = nil;
        }
        if (identification != nil) {
            NSError *error = nil;
            id revoked = nil;
            @try {
                revoked = ((id (*)(id, SEL, id, id, unsigned long long, BOOL, id, NSError **))
                    (void *)objc_msgSend)(manager, byIdentification, identification,
                        @"MeiFlowPullDown", 0ULL, YES, nil, &error);
            } @catch (__unused NSException *exception) {
                revoked = nil;
            }
            NSUInteger revokedCount = [revoked isKindOfClass:NSArray.class] ?
                [(NSArray *)revoked count] : (revoked != nil ? 1 : 0);
            if (route != NULL) {
                *route = [NSString stringWithFormat:@"revoke-identification managerClass=%@ revoked=%lu error=%ld",
                    NSStringFromClass([manager class]), (unsigned long)revokedCount,
                    (long)error.code];
            }
            if (revokedCount > 0) return YES;
        }
    }

    SEL byRequest = NSSelectorFromString(MFBannerRevokeRequestSelector);
    id source = MFBannerFindResponder(destination, byRequest);
    NSString *sourceTypes = MFBannerArgumentTypes(source, byRequest);
    if (identified && source != nil && [sourceTypes isEqualToString:@"@,@,B,@,^@"]) {
        NSError *error = nil;
        BOOL revoked = NO;
        @try {
            revoked = ((BOOL (*)(id, SEL, id, id, BOOL, id, NSError **))
                (void *)objc_msgSend)(source, byRequest, requestIdentifier,
                    @"MeiFlowPullDown", YES, nil, &error);
        } @catch (__unused NSException *exception) {
            revoked = NO;
        }
        if (route != NULL) {
            *route = [NSString stringWithFormat:@"revoke-request sourceClass=%@ revoked=%d error=%ld",
                NSStringFromClass([source class]), revoked, (long)error.code];
        }
        if (revoked) return YES;
    }
    if (route != NULL && *route == nil) {
        *route = [NSString stringWithFormat:@"revoke-unavailable identified=%d managerClass=%@ managerTypes=%@ identificationClass=%d sourceClass=%@ sourceTypes=%@",
            identified, manager == nil ? @"" : NSStringFromClass([manager class]),
            managerTypes ?: @"", identificationClass != Nil,
            source == nil ? @"" : NSStringFromClass([source class]), sourceTypes ?: @""];
    }
    return NO;
}

static BOOL MFBannerWithdraw(id requestPresenter, id destination);

// A banner the finger has dragged is "sticky": the destination keeps it until
// its own timer. SpringBoard's destination can dismiss its presented banner
// even then (iOS 17.1.1: -_dismissPresentedBannerAnimated:reason:forceIfSticky:).
static NSString * const MFBannerDestinationDismissSelector =
    @"_dismissPresentedBannerAnimated:reason:forceIfSticky:";
static NSTimeInterval const MFBannerDragWaitInterval = 0.05;
static NSUInteger const MFBannerDragWaitMaximumAttempts = 20;

static BOOL MFBannerReadBool(id object, NSString *selectorName, BOOL *value) {
    SEL selector = NSSelectorFromString(selectorName);
    Method method = object == nil ? NULL :
        class_getInstanceMethod([object class], selector);
    char returnType[4] = {0};
    if (method != NULL) method_getReturnType(method, returnType, sizeof(returnType));
    if (method == NULL || method_getNumberOfArguments(method) != 2 ||
        (returnType[0] != 'B' && returnType[0] != 'c')) {
        return NO;
    }
    @try {
        *value = ((BOOL (*)(id, SEL))(void *)objc_msgSend)(object, selector);
    } @catch (__unused NSException *exception) {
        return NO;
    }
    return YES;
}

// "dismissed", "not-presented" (another banner, or none, is on screen now),
// or "unavailable" when the selectors do not match this build.
static NSString *MFBannerDestinationDismiss(id requestPresenter, id destination) {
    SEL dismiss = NSSelectorFromString(MFBannerDestinationDismissSelector);
    Method method = class_getInstanceMethod([destination class], dismiss);
    char returnType[4] = {0};
    if (method != NULL) method_getReturnType(method, returnType, sizeof(returnType));
    if (method == NULL || returnType[0] != 'v' ||
        ![MFBannerArgumentTypes(destination, dismiss) isEqualToString:@"B,@,B"]) {
        return @"unavailable";
    }
    // Only the banner that was pulled down: compare its request with the one
    // the destination presents now.
    id pulledRequest = MFBannerReadObject(requestPresenter, @"notificationRequest");
    id presented = MFBannerReadObject(destination, @"presentedBanner");
    SEL requestFromPresentable = NSSelectorFromString(@"_requestFromPresentable:");
    id presentedRequest = nil;
    if (presented != nil &&
        [MFBannerArgumentTypes(destination, requestFromPresentable) isEqualToString:@"@"]) {
        @try {
            presentedRequest = ((id (*)(id, SEL, id))(void *)objc_msgSend)(
                destination, requestFromPresentable, presented);
        } @catch (__unused NSException *exception) {
            presentedRequest = nil;
        }
    }
    if (presented == nil || pulledRequest == nil || presentedRequest == nil ||
        !(presentedRequest == pulledRequest || [presentedRequest isEqual:pulledRequest])) {
        return @"not-presented";
    }
    @try {
        ((void (*)(id, SEL, BOOL, id, BOOL))(void *)objc_msgSend)(
            destination, dismiss, YES, @"MeiFlowPullDown", YES);
    } @catch (__unused NSException *exception) {
        return @"unavailable";
    }
    return @"dismissed";
}

static void MFBannerDismissAfterRelease(id requestPresenter, id destination,
                                        CFTimeInterval consumedAt, NSUInteger attempt) {
    BOOL dragging = NO;
    BOOL draggingKnown = MFBannerReadBool(destination, @"_isPresentedBannerBeingDragged", &dragging);
    if (draggingKnown && dragging && attempt < MFBannerDragWaitMaximumAttempts) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
            (int64_t)(MFBannerDragWaitInterval * NSEC_PER_SEC)),
            dispatch_get_main_queue(), ^{
            MFBannerDismissAfterRelease(requestPresenter, destination, consumedAt, attempt + 1);
        });
        return;
    }
    BOOL sticky = NO;
    BOOL stickyKnown = MFBannerReadBool(destination, @"_isPresentingStickyBanner", &sticky);
    NSString *destinationResult = MFBannerDestinationDismiss(requestPresenter, destination);
    NSString *route = nil;
    BOOL revoked = NO;
    BOOL withdrawn = NO;
    if ([destinationResult isEqualToString:@"unavailable"]) {
        @try {
            revoked = MFBannerRevoke(requestPresenter, destination, &route);
        } @catch (__unused NSException *exception) {
            revoked = NO;
        }
        withdrawn = !revoked && MFBannerWithdraw(requestPresenter, destination);
    }
    NSLog(@"[MeiFlow] notification-small-window stage=banner-dismissed destination=%@ sticky=%@ dragWaits=%lu revoked=%d withdrawn=%d afterConsumeMs=%.0f route=%@ systemActionExecuted=0",
          destinationResult, stickyKnown ? (sticky ? @"1" : @"0") : @"?",
          (unsigned long)attempt, revoked, withdrawn,
          (CACurrentMediaTime() - consumedAt) * 1000.0, route ?: @"");
}

static BOOL MFBannerWithdraw(id requestPresenter, id destination) {
    id notificationRequest = MFBannerReadObject(requestPresenter, @"notificationRequest");
    SEL withdraw = NSSelectorFromString(@"withdrawNotificationRequest:");
    if (notificationRequest == nil ||
        ![MFBannerArgumentTypes(destination, withdraw) isEqualToString:@"@"]) {
        return NO;
    }
    @try {
        ((void (*)(id, SEL, id))(void *)objc_msgSend)(destination, withdraw, notificationRequest);
    } @catch (__unused NSException *exception) {
        return NO;
    }
    return YES;
}

void MFNotificationBannerDismissConsumed(id requestPresenter, id destination) {
    if (!NSThread.isMainThread || requestPresenter == nil || destination == nil) return;
    static NSUInteger diagnosticCalls = 0;
    if (diagnosticCalls < MFNotificationBannerDiagnosticCalls) {
        diagnosticCalls += 1;
        NSArray *keywords = @[@"dismiss", @"revoke", @"withdraw", @"stage",
                              @"transition", @"presentable", @"banner"];
        MFBannerLogChunks([NSString stringWithFormat:@"destination-%@",
                              NSStringFromClass([destination class])],
                          MFBannerMethodNames([destination class], NO, keywords));
        MFBannerLogChunks(@"destination-ivars", MFBannerIvarNames([destination class]));
        MFBannerLogChunks([NSString stringWithFormat:@"presenter-%@",
                              NSStringFromClass([requestPresenter class])],
                          MFBannerMethodNames([requestPresenter class], NO,
                              @[@"dismiss", @"revoke", @"stage", @"transition",
                                @"requester", @"requestidentifier", @"presentable"]));
        for (NSString *className in @[@"SBBannerManager", @"SBBannerController",
                                       @"BNBannerSource"]) {
            Class cls = NSClassFromString(className);
            if (cls == Nil) continue;
            NSArray *revoke = @[@"revoke", @"dismiss"];
            MFBannerLogChunks(className, [MFBannerMethodNames(cls, NO, revoke)
                arrayByAddingObjectsFromArray:MFBannerMethodNames(cls, YES,
                    @[@"shared", @"instance", @"revoke"])]);
        }
    }
    CFTimeInterval consumedAt = CACurrentMediaTime();
    // The declined expansion finishes first; the banner leaves on the next
    // turn, or as soon as the finger lets go of it (bounded wait).
    dispatch_async(dispatch_get_main_queue(), ^{
        MFBannerDismissAfterRelease(requestPresenter, destination, consumedAt, 0);
    });
}

void MFNotificationBannerLogTransition(id destination, const void *stage,
                                       long trigger, BOOL consumed) {
    static NSUInteger logged = 0;
    if (!NSThread.isMainThread || logged >= MFNotificationBannerTransitionLogLimit) return;
    logged += 1;
    SEL selector = NSSelectorFromString(
        @"notificationRequestPresenter:shouldTransitionToStage:forTrigger:completionBlock:");
    Method method = destination == nil ? NULL :
        class_getInstanceMethod([destination class], selector);
    char stageType[16] = {0};
    if (method != NULL) method_getArgumentType(method, 3, stageType, sizeof(stageType));
    NSString *stageClass = @"";
    NSString *stageValue = @"";
    if (stageType[0] == '@' && stage != NULL) {
        id object = (__bridge id)stage;
        stageClass = NSStringFromClass([object class]) ?: @"";
        // SpringBoard's own stage constants, never notification content.
        if ([object isKindOfClass:NSString.class] && [(NSString *)object length] <= 64) {
            stageValue = object;
        } else if ([object isKindOfClass:NSNumber.class]) {
            stageValue = [object stringValue];
        }
    } else {
        stageValue = [NSString stringWithFormat:@"%ld", (long)(intptr_t)stage];
    }
    NSLog(@"[MeiFlow] notification-banner-transition stageType=%s stageClass=%@ stage=%@ trigger=%ld consumed=%d",
          stageType, stageClass, stageValue, trigger, consumed);
}
