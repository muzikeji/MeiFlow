#import "MFPlatformConversationGetterDiagnosticProbe.h"

#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import <stdlib.h>
#import <string.h>
#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

#import "../Barrage/MFBridgeTransport.h"

static NSString * const MFGetterProbeQQBundle = @"com.tencent.mqq";
static NSString * const MFGetterProbeQQProcess = @"QQ";
static NSString * const MFGetterProbeQQVersion = @"9.3.35";
static NSString * const MFGetterProbeQQBuild = @"9.3.35.609";
static NSString * const MFGetterProbeDouyinBundle =
    @"com.ss.iphone.ugc.Aweme";
static NSString * const MFGetterProbeDouyinProcess = @"Aweme";
static NSString * const MFGetterProbeDouyinVersion = @"39.9.0";
static NSString * const MFGetterProbeDouyinBuild = @"399017";
static NSString * const MFGetterProbeDouyinController =
    @"AWEIMMessageListViewController";
static NSString * const MFGetterProbeDouyinImage = @"AwemeCore";
static uint64_t const MFGetterProbeDouyinConversationIDOffset = 513169468;
static uint64_t const MFGetterProbeDouyinConversationShortIDOffset = 513169540;
static NSString * const MFGetterProbeQQControllerOwner =
    @"NTAIOChat.NTAIOChatViewController";
static NSString * const MFGetterProbeQQContextClass =
    @"AIOChatParameter.AIOChatContext";
static NSString * const MFGetterProbeQQImage = @"QQ";
static uint64_t const MFGetterProbeQQContextGetterOffset = 134031840;
static NSUInteger const MFGetterProbeMaximumDouyinObservations = 12;
static NSUInteger const MFGetterProbeMaximumQQObservations = 12;
static NSUInteger const MFGetterProbeMaximumQQMetadataRows = 80;
static NSUInteger const MFGetterProbeMaximumFingerprintAttempts = 4;

static IMP MFGetterProbeOriginalViewDidAppear;

@interface MFPlatformConversationGetterDiagnosticProbe ()

@property (nonatomic, assign) BOOL started;
@property (nonatomic, copy) NSString *platformIdentifier;
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, assign) BOOL fingerprintReady;
@property (nonatomic, assign) NSUInteger douyinObservationSequence;
@property (nonatomic, assign) NSUInteger qqObservationSequence;
@property (nonatomic, assign) BOOL qqContextMetadataEmitted;

- (void)observeViewControllerDidAppear:(UIViewController *)controller;

@end

static const void *MFGetterProbeNormalizedIMP(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static Method MFGetterProbeDirectInstanceMethod(Class candidate, SEL selector) {
    if (candidate == Nil || selector == NULL) {
        return NULL;
    }
    unsigned int count = 0;
    Method *methods = class_copyMethodList(candidate, &count);
    Method result = NULL;
    for (unsigned int index = 0; index < count; index += 1) {
        if (method_getName(methods[index]) == selector) {
            result = methods[index];
            break;
        }
    }
    free(methods);
    return result;
}

static BOOL MFGetterProbeMethodLocation(
    Method method,
    NSString **imageName,
    uint64_t *offset
) {
    IMP implementation = method == NULL ? NULL :
        method_getImplementation(method);
    const void *normalized = implementation == NULL ? NULL :
        MFGetterProbeNormalizedIMP(implementation);
    Dl_info info = {0};
    if (normalized == NULL || dladdr(normalized, &info) == 0 ||
        info.dli_fname == NULL || info.dli_fbase == NULL ||
        (uintptr_t)normalized < (uintptr_t)info.dli_fbase) {
        return NO;
    }
    if (imageName != NULL) {
        NSString *path = [NSString stringWithUTF8String:info.dli_fname];
        *imageName = path.lastPathComponent ?: @"";
    }
    if (offset != NULL) {
        *offset = (uint64_t)((uintptr_t)normalized -
            (uintptr_t)info.dli_fbase);
    }
    return YES;
}

static BOOL MFGetterProbeViewDidAppearContract(Method method) {
    if (method == NULL || method_getNumberOfArguments(method) != 3) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    char *argumentType = method_copyArgumentType(method, 2);
    BOOL valid = returnType != NULL && returnType[0] == 'v' &&
        argumentType != NULL &&
        (argumentType[0] == 'B' || argumentType[0] == 'c' ||
         argumentType[0] == 'C');
    free(returnType);
    free(argumentType);
    return valid;
}

static void MFGetterProbeViewDidAppearHook(
    UIViewController *controller,
    SEL selector,
    BOOL animated
) {
    if (MFGetterProbeOriginalViewDidAppear != NULL) {
        ((void (*)(id, SEL, BOOL))(void *)
            MFGetterProbeOriginalViewDidAppear)(controller, selector, animated);
    }
    [[MFPlatformConversationGetterDiagnosticProbe sharedProbe]
        observeViewControllerDidAppear:controller];
}

static BOOL MFGetterProbeMetadataNameIsRelevant(NSString *name) {
    NSString *lower = name.lowercaseString;
    if (lower.length == 0 || lower.length > 180) {
        return NO;
    }
    for (NSString *token in @[
            @"chat", @"aio", @"context", @"parameter", @"peer",
            @"uid", @"uin", @"contact", @"session", @"info"
        ]) {
        if ([lower containsString:token]) {
            return YES;
        }
    }
    return NO;
}

static NSString *MFGetterProbeIdentityCandidate(
    id value,
    NSString **kind
) {
    if ([value isKindOfClass:NSString.class]) {
        NSString *string = value;
        BOOL valid = string.length > 0 && string.length <= 256 &&
            [string lengthOfBytesUsingEncoding:NSUTF8StringEncoding] <= 512 &&
            [string rangeOfCharacterFromSet:
                NSCharacterSet.controlCharacterSet].location == NSNotFound;
        if (valid) {
            if (kind != NULL) {
                *kind = @"string";
            }
            return string;
        }
        return nil;
    }
    if ([value isKindOfClass:NSNumber.class] &&
        CFGetTypeID((__bridge CFTypeRef)value) != CFBooleanGetTypeID() &&
        !CFNumberIsFloatType((__bridge CFNumberRef)value)) {
        int64_t integer = 0;
        if (CFNumberGetValue((__bridge CFNumberRef)value,
                             kCFNumberSInt64Type,
                             &integer) && integer > 0) {
            NSString *string = [NSString stringWithFormat:@"%lld",
                (long long)integer];
            if (kind != NULL) {
                *kind = @"positive-integer";
            }
            return string;
        }
    }
    return nil;
}

static NSDictionary<NSString *, id> *MFGetterProbeInvokeQQObjectGetter(
    id receiver,
    Class ownerClass,
    NSString *selectorName,
    uint64_t expectedOffset,
    BOOL requireExpectedOffset,
    id _Nullable * _Nullable returnedValue
) {
    SEL selector = NSSelectorFromString(selectorName);
    Method method = MFGetterProbeDirectInstanceMethod(ownerClass, selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    NSString *imageName = @"";
    uint64_t offset = 0;
    BOOL locationKnown = MFGetterProbeMethodLocation(
        method, &imageName, &offset);
    BOOL contract = receiver != nil && method != NULL && types != NULL &&
        strcmp(types, "@16@0:8") == 0 &&
        method_getNumberOfArguments(method) == 2 && locationKnown &&
        [imageName isEqualToString:MFGetterProbeQQImage] &&
        (!requireExpectedOffset || offset == expectedOffset);
    id value = nil;
    BOOL invoked = NO;
    BOOL threwException = NO;
    if (contract) {
        IMP implementation = method_getImplementation(method);
        @try {
            id (*getter)(id, SEL) = (id (*)(id, SEL))(void *)implementation;
            value = getter(receiver, selector);
            invoked = YES;
        } @catch (__unused NSException *exception) {
            threwException = YES;
        }
    }
    if (returnedValue != NULL) {
        *returnedValue = value;
    }
    return @{
        @"selector": selectorName,
        @"owner": ownerClass == Nil ? @"" :
            NSStringFromClass(ownerClass),
        @"contract": @(contract),
        @"types": types == NULL ? @"" :
            [NSString stringWithUTF8String:types],
        @"arguments": @(method == NULL ? 0 :
            method_getNumberOfArguments(method)),
        @"image": imageName,
        @"offsetKnown": @(locationKnown),
        @"offset": @(offset),
        @"invoked": @(invoked),
        @"threwException": @(threwException),
        @"returnedClass": value == nil ? @"" :
            NSStringFromClass([value class])
    };
}

@implementation MFPlatformConversationGetterDiagnosticProbe

+ (instancetype)sharedProbe {
    static MFPlatformConversationGetterDiagnosticProbe *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFPlatformConversationGetterDiagnosticProbe new];
    });
    return probe;
}

- (void)prepareFingerprintScopeAttempt:(NSUInteger)attempt {
    if (self.fingerprintReady ||
        attempt >= MFGetterProbeMaximumFingerprintAttempts) {
        return;
    }
    NSString *bundleIdentifier = self.bundleIdentifier;
    NSTimeInterval delay = attempt == 0 ? 0.0 :
        (attempt == 1 ? 0.15 : (attempt == 2 ? 0.35 : 0.70));
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(delay * NSEC_PER_SEC)),
                   dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        BOOL ready = [MFBridgeTransport
            prepareConversationDiagnosticFingerprintForBundleIdentifier:
                bundleIdentifier];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (ready) {
                self.fingerprintReady = YES;
            }
            NSLog(@"[MeiFlow] conversation-getter-diagnostic event=fingerprint-scope platform=%@ attempt=%lu ready=%d final=%d keyLogged=0 identityLogged=0 contentCaptured=0",
                  self.platformIdentifier,
                  (unsigned long)(attempt + 1),
                  ready,
                  ready || attempt + 1 >=
                    MFGetterProbeMaximumFingerprintAttempts);
            if (!ready) {
                [self prepareFingerprintScopeAttempt:attempt + 1];
            }
        });
    });
}

- (NSDictionary<NSString *, id> *)invokeDouyinGetter:
        (NSString *)selectorName
        onController:(UIViewController *)controller
        expectedOffset:(uint64_t)expectedOffset
        candidate:(NSString * _Nullable * _Nullable)candidate {
    SEL selector = NSSelectorFromString(selectorName);
    Method method = MFGetterProbeDirectInstanceMethod(controller.class,
                                                       selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    NSString *imageName = @"";
    uint64_t offset = 0;
    BOOL locationKnown = MFGetterProbeMethodLocation(
        method, &imageName, &offset);
    BOOL contract = method != NULL && types != NULL &&
        strcmp(types, "@16@0:8") == 0 &&
        method_getNumberOfArguments(method) == 2 && locationKnown &&
        [imageName isEqualToString:MFGetterProbeDouyinImage] &&
        offset == expectedOffset;
    id value = nil;
    BOOL invoked = NO;
    BOOL threwException = NO;
    if (contract) {
        IMP implementation = method_getImplementation(method);
        @try {
            id (*getter)(id, SEL) = (id (*)(id, SEL))(void *)implementation;
            value = getter(controller, selector);
            invoked = YES;
        } @catch (__unused NSException *exception) {
            threwException = YES;
            value = nil;
        }
    }
    NSString *valueKind = @"";
    NSString *normalized = MFGetterProbeIdentityCandidate(value, &valueKind);
    BOOL bounded = normalized.length > 0;
    if (candidate != NULL) {
        *candidate = bounded ? normalized : nil;
    }
    NSString *fingerprint = bounded && self.fingerprintReady ?
        [MFBridgeTransport
            conversationDiagnosticFingerprintForCandidate:normalized] : nil;
    return @{
        @"selector": selectorName,
        @"contract": @(contract),
        @"types": types == NULL ? @"" :
            [NSString stringWithUTF8String:types],
        @"arguments": @(method == NULL ? 0 :
            method_getNumberOfArguments(method)),
        @"image": imageName,
        @"offset": @(offset),
        @"invoked": @(invoked),
        @"threwException": @(threwException),
        @"returnedClass": value == nil ? @"" :
            NSStringFromClass([value class]),
        @"valueKind": valueKind,
        @"bounded": @(bounded),
        @"length": @(bounded ? normalized.length : 0),
        @"fingerprint": fingerprint ?: @""
    };
}

- (void)emitDouyinGetterForController:(UIViewController *)controller
                             sequence:(NSUInteger)sequence {
    if (!NSThread.isMainThread || controller.viewIfLoaded.window == nil ||
        ![NSStringFromClass(controller.class)
            isEqualToString:MFGetterProbeDouyinController]) {
        return;
    }
    NSString *conversationIDCandidate = nil;
    NSString *conversationShortIDCandidate = nil;
    NSDictionary<NSString *, id> *conversationID =
        [self invokeDouyinGetter:@"msg_conversationID"
                    onController:controller
                  expectedOffset:
                    MFGetterProbeDouyinConversationIDOffset
                       candidate:&conversationIDCandidate];
    NSDictionary<NSString *, id> *conversationShortID =
        [self invokeDouyinGetter:@"msg_conversationShortID"
                    onController:controller
                  expectedOffset:
                    MFGetterProbeDouyinConversationShortIDOffset
                       candidate:&conversationShortIDCandidate];
    NSString *firstFingerprint = conversationID[@"fingerprint"];
    NSString *secondFingerprint = conversationShortID[@"fingerprint"];
    BOOL fingerprintsAvailable = firstFingerprint.length == 24 &&
        secondFingerprint.length == 24;
    BOOL valuesEqual = fingerprintsAvailable &&
        [firstFingerprint isEqualToString:secondFingerprint];
    NSMutableDictionary<NSString *, NSString *> *candidates =
        [NSMutableDictionary dictionary];
    if (conversationIDCandidate.length > 0) {
        candidates[@"conversationID"] = conversationIDCandidate;
    }
    if (conversationShortIDCandidate.length > 0) {
        candidates[@"conversationShortID"] = conversationShortIDCandidate;
    }
    NSDictionary *comparison = self.fingerprintReady && candidates.count > 0 ?
        [MFBridgeTransport compareConversationDiagnosticCandidates:candidates
            bundleIdentifier:self.bundleIdentifier] : nil;
    NSLog(@"[MeiFlow] conversation-getter-diagnostic event=douyin-getters sequence=%lu controller=%@ fingerprintReady=%d conversationIDDiagnostic=%@ conversationShortIDDiagnostic=%@ valuesEqual=%d comparison=%@ getterCount=2 navigationMutated=0 storeMutated=0 dockMutated=0 rawValueLogged=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
          (unsigned long)sequence,
          MFGetterProbeDouyinController,
          self.fingerprintReady,
          conversationID,
          conversationShortID,
          valuesEqual,
          comparison ?: @{});
}

- (void)emitQQMetadataForController:(UIViewController *)controller {
    NSString *controllerClass = NSStringFromClass(controller.class);
    if (![controllerClass isEqualToString:@"C2CAIOChatViewController"] &&
        ![controllerClass isEqualToString:
            @"GroupAIOChat.GroupAIOChatViewController"]) {
        return;
    }
    if (self.qqObservationSequence >= MFGetterProbeMaximumQQObservations) {
        return;
    }
    self.qqObservationSequence += 1;
    Class ownerClass = NSClassFromString(MFGetterProbeQQControllerOwner);
    Class contextClass = NSClassFromString(MFGetterProbeQQContextClass);
    id context = nil;
    NSDictionary *contextDiagnostic = MFGetterProbeInvokeQQObjectGetter(
        controller,
        ownerClass,
        @"getAIOChatContext",
        MFGetterProbeQQContextGetterOffset,
        YES,
        &context);
    BOOL exactContext = context != nil && contextClass != Nil &&
        [context isMemberOfClass:contextClass];
    id peerUidValue = nil;
    id peerUinValue = nil;
    NSDictionary *peerUidDiagnostic = MFGetterProbeInvokeQQObjectGetter(
        exactContext ? context : nil,
        contextClass,
        @"peerUid",
        0,
        NO,
        &peerUidValue);
    NSDictionary *peerUinDiagnostic = MFGetterProbeInvokeQQObjectGetter(
        exactContext ? context : nil,
        contextClass,
        @"peerUin",
        0,
        NO,
        &peerUinValue);
    NSString *peerUidKind = @"";
    NSString *peerUinKind = @"";
    NSString *peerUidCandidate = MFGetterProbeIdentityCandidate(
        peerUidValue, &peerUidKind);
    NSString *peerUinCandidate = MFGetterProbeIdentityCandidate(
        peerUinValue, &peerUinKind);
    NSMutableDictionary<NSString *, NSString *> *candidates =
        [NSMutableDictionary dictionary];
    if (peerUidCandidate.length > 0) {
        candidates[@"peerUid"] = peerUidCandidate;
    }
    if (peerUinCandidate.length > 0) {
        candidates[@"peerUin"] = peerUinCandidate;
    }
    NSDictionary *comparison = self.fingerprintReady && candidates.count > 0 ?
        [MFBridgeTransport compareConversationDiagnosticCandidates:candidates
            bundleIdentifier:self.bundleIdentifier] : nil;
    NSUInteger emitted = 0;
    if (contextClass != Nil && !self.qqContextMetadataEmitted) {
        self.qqContextMetadataEmitted = YES;
        unsigned int methodCount = 0;
        Method *methods = class_copyMethodList(contextClass, &methodCount);
        for (unsigned int index = 0;
             index < methodCount &&
                emitted < MFGetterProbeMaximumQQMetadataRows;
             index += 1) {
            Method method = methods[index];
            NSString *selectorName = NSStringFromSelector(
                method_getName(method));
            if (!MFGetterProbeMetadataNameIsRelevant(selectorName)) {
                continue;
            }
            NSString *imageName = @"";
            uint64_t offset = 0;
            BOOL locationKnown = MFGetterProbeMethodLocation(
                method, &imageName, &offset);
            const char *types = method_getTypeEncoding(method);
            NSLog(@"[MeiFlow] conversation-getter-diagnostic event=qq-context-method controller=%@ owner=%@ selector=%@ types=%@ arguments=%u image=%@ offsetKnown=%d offset=%llu privateInvocation=0 fieldRead=0 rawValueLogged=0 identityLogged=0 contentCaptured=0",
                  controllerClass,
                  MFGetterProbeQQContextClass,
                  selectorName ?: @"",
                  types == NULL ? @"" :
                    [NSString stringWithUTF8String:types],
                  method_getNumberOfArguments(method),
                  imageName,
                  locationKnown,
                  (unsigned long long)offset);
            emitted += 1;
        }
        free(methods);
    }
    NSLog(@"[MeiFlow] conversation-getter-diagnostic event=qq-context controller=%@ fingerprintReady=%d contextDiagnostic=%@ exactContext=%d peerUidDiagnostic=%@ peerUidKind=%@ peerUidLength=%lu peerUidFingerprint=%@ peerUinDiagnostic=%@ peerUinKind=%@ peerUinLength=%lu peerUinFingerprint=%@ comparison=%@ metadataRows=%lu privateGetterInvocationBounded=1 navigationMutated=0 storeMutated=0 dockMutated=0 rawValueLogged=0 identityLogged=0 contentCaptured=0",
          controllerClass,
          self.fingerprintReady,
          contextDiagnostic,
          exactContext,
          peerUidDiagnostic,
          peerUidKind,
          (unsigned long)peerUidCandidate.length,
          self.fingerprintReady && peerUidCandidate.length > 0 ?
            [MFBridgeTransport
                conversationDiagnosticFingerprintForCandidate:
                    peerUidCandidate] : @"",
          peerUinDiagnostic,
          peerUinKind,
          (unsigned long)peerUinCandidate.length,
          self.fingerprintReady && peerUinCandidate.length > 0 ?
            [MFBridgeTransport
                conversationDiagnosticFingerprintForCandidate:
                    peerUinCandidate] : @"",
          comparison ?: @{},
          (unsigned long)emitted);
}

- (void)observeViewControllerDidAppear:(UIViewController *)controller {
    if (!self.started || controller == nil || !NSThread.isMainThread) {
        return;
    }
    if ([self.platformIdentifier isEqualToString:@"qq"]) {
        [self emitQQMetadataForController:controller];
        return;
    }
    if (self.douyinObservationSequence >=
            MFGetterProbeMaximumDouyinObservations ||
        ![NSStringFromClass(controller.class)
            isEqualToString:MFGetterProbeDouyinController]) {
        return;
    }
    self.douyinObservationSequence += 1;
    NSUInteger sequence = self.douyinObservationSequence;
    __weak typeof(self) weakSelf = self;
    __weak UIViewController *weakController = controller;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(0.12 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [weakSelf emitDouyinGetterForController:weakController
                                       sequence:sequence];
    });
}

- (void)start {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self start];
        });
        return;
    }
    if (self.started) {
        return;
    }
    NSString *bundleIdentifier = NSBundle.mainBundle.bundleIdentifier ?: @"";
    NSString *processName = NSProcessInfo.processInfo.processName ?: @"";
    NSDictionary *info = NSBundle.mainBundle.infoDictionary ?: @{};
    NSString *version = [info[@"CFBundleShortVersionString"]
        isKindOfClass:NSString.class] ?
            info[@"CFBundleShortVersionString"] : @"";
    NSString *build = [info[@"CFBundleVersion"]
        isKindOfClass:NSString.class] ? info[@"CFBundleVersion"] : @"";
    BOOL exactQQ = [bundleIdentifier isEqualToString:MFGetterProbeQQBundle] &&
        [processName isEqualToString:MFGetterProbeQQProcess] &&
        [version isEqualToString:MFGetterProbeQQVersion] &&
        [build isEqualToString:MFGetterProbeQQBuild];
    BOOL exactDouyin = [bundleIdentifier
            isEqualToString:MFGetterProbeDouyinBundle] &&
        [processName isEqualToString:MFGetterProbeDouyinProcess] &&
        [version isEqualToString:MFGetterProbeDouyinVersion] &&
        [build isEqualToString:MFGetterProbeDouyinBuild];
    if (!exactQQ && !exactDouyin) {
        NSLog(@"[MeiFlow] conversation-getter-diagnostic event=host-rejected bundle=%@ process=%@ version=%@ build=%@ failClosed=1 privateInvocation=0 identityLogged=0 contentCaptured=0",
              bundleIdentifier, processName, version, build);
        return;
    }
    Method viewDidAppearMethod = class_getInstanceMethod(
        UIViewController.class, @selector(viewDidAppear:));
    if (!MFGetterProbeViewDidAppearContract(viewDidAppearMethod)) {
        NSLog(@"[MeiFlow] conversation-getter-diagnostic event=hook-rejected reason=public-uikit-contract failClosed=1 privateInvocation=0 identityLogged=0 contentCaptured=0");
        return;
    }
    MFGetterProbeOriginalViewDidAppear = method_setImplementation(
        viewDidAppearMethod,
        (IMP)(void *)MFGetterProbeViewDidAppearHook);
    if (MFGetterProbeOriginalViewDidAppear == NULL) {
        NSLog(@"[MeiFlow] conversation-getter-diagnostic event=hook-rejected reason=no-original failClosed=1 privateInvocation=0 identityLogged=0 contentCaptured=0");
        return;
    }
    self.platformIdentifier = exactQQ ? @"qq" : @"douyin";
    self.bundleIdentifier = bundleIdentifier;
    self.started = YES;
    [self prepareFingerprintScopeAttempt:0];
    NSLog(@"[MeiFlow] conversation-getter-diagnostic event=started platform=%@ bundle=%@ process=%@ version=%@ build=%@ douyinGetterCount=2 qqGetterCount=3 navigationMutated=0 storeMutated=0 dockMutated=0 rawValueLogged=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
          self.platformIdentifier,
          bundleIdentifier,
          processName,
          version,
          build);
}

@end
