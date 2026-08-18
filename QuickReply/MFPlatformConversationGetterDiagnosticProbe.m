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
static NSUInteger const MFGetterProbeMaximumDouyinObservations = 12;
static NSUInteger const MFGetterProbeMaximumQQMetadataRows = 160;
static NSUInteger const MFGetterProbeMaximumQQClassDepth = 10;

static IMP MFGetterProbeOriginalViewDidAppear;

@interface MFPlatformConversationGetterDiagnosticProbe ()

@property (nonatomic, assign) BOOL started;
@property (nonatomic, copy) NSString *platformIdentifier;
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, assign) BOOL fingerprintReady;
@property (nonatomic, assign) NSUInteger douyinObservationSequence;
@property (nonatomic, strong) NSMutableSet<NSString *> *qqMetadataControllers;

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

@implementation MFPlatformConversationGetterDiagnosticProbe

+ (instancetype)sharedProbe {
    static MFPlatformConversationGetterDiagnosticProbe *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFPlatformConversationGetterDiagnosticProbe new];
    });
    return probe;
}

- (void)prepareFingerprintScope {
    NSString *bundleIdentifier = self.bundleIdentifier;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        BOOL ready = [MFBridgeTransport
            prepareConversationDiagnosticFingerprintForBundleIdentifier:
                bundleIdentifier];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.fingerprintReady = ready;
            NSLog(@"[MeiFlow] conversation-getter-diagnostic event=fingerprint-scope platform=%@ ready=%d keyLogged=0 identityLogged=0 contentCaptured=0",
                  self.platformIdentifier,
                  ready);
        });
    });
}

- (NSDictionary<NSString *, id> *)invokeDouyinGetter:
        (NSString *)selectorName
        onController:(UIViewController *)controller
        expectedOffset:(uint64_t)expectedOffset {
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
    BOOL stringValue = [value isKindOfClass:NSString.class];
    NSString *string = stringValue ? value : nil;
    BOOL bounded = string.length > 0 && string.length <= 256 &&
        [string lengthOfBytesUsingEncoding:NSUTF8StringEncoding] <= 512 &&
        [string rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location == NSNotFound;
    NSString *fingerprint = bounded && self.fingerprintReady ?
        [MFBridgeTransport
            conversationDiagnosticFingerprintForCandidate:string] : nil;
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
        @"stringValue": @(stringValue),
        @"bounded": @(bounded),
        @"length": @(bounded ? string.length : 0),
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
    NSDictionary<NSString *, id> *conversationID =
        [self invokeDouyinGetter:@"msg_conversationID"
                    onController:controller
                  expectedOffset:
                    MFGetterProbeDouyinConversationIDOffset];
    NSDictionary<NSString *, id> *conversationShortID =
        [self invokeDouyinGetter:@"msg_conversationShortID"
                    onController:controller
                  expectedOffset:
                    MFGetterProbeDouyinConversationShortIDOffset];
    NSString *firstFingerprint = conversationID[@"fingerprint"];
    NSString *secondFingerprint = conversationShortID[@"fingerprint"];
    BOOL fingerprintsAvailable = firstFingerprint.length == 24 &&
        secondFingerprint.length == 24;
    BOOL valuesEqual = fingerprintsAvailable &&
        [firstFingerprint isEqualToString:secondFingerprint];
    NSLog(@"[MeiFlow] conversation-getter-diagnostic event=douyin-getters sequence=%lu controller=%@ fingerprintReady=%d conversationIDDiagnostic=%@ conversationShortIDDiagnostic=%@ valuesEqual=%d getterCount=2 navigationMutated=0 storeMutated=0 dockMutated=0 rawValueLogged=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
          (unsigned long)sequence,
          MFGetterProbeDouyinController,
          self.fingerprintReady,
          conversationID,
          conversationShortID,
          valuesEqual);
}

- (void)emitQQMetadataForController:(UIViewController *)controller {
    NSString *controllerClass = NSStringFromClass(controller.class);
    if (![controllerClass isEqualToString:@"C2CAIOChatViewController"] &&
        ![controllerClass isEqualToString:
            @"GroupAIOChat.GroupAIOChatViewController"]) {
        return;
    }
    if ([self.qqMetadataControllers containsObject:controllerClass]) {
        return;
    }
    [self.qqMetadataControllers addObject:controllerClass];
    NSUInteger emitted = 0;
    NSMutableArray<Class> *classes = [NSMutableArray array];
    for (Class current = controller.class;
         current != Nil && classes.count < MFGetterProbeMaximumQQClassDepth;
         current = class_getSuperclass(current)) {
        [classes addObject:current];
    }
    Class contextClass = NSClassFromString(@"AIOChatParameter.AIOChatContext");
    if (contextClass != Nil) {
        [classes addObject:contextClass];
    }
    for (Class current in classes) {
        if (emitted >= MFGetterProbeMaximumQQMetadataRows) {
            break;
        }
        NSString *className = NSStringFromClass(current) ?: @"";
        unsigned int methodCount = 0;
        Method *methods = class_copyMethodList(current, &methodCount);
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
            NSLog(@"[MeiFlow] conversation-getter-diagnostic event=qq-method controller=%@ owner=%@ selector=%@ types=%@ arguments=%u image=%@ offsetKnown=%d offset=%llu privateInvocation=0 fieldRead=0 rawValueLogged=0 identityLogged=0 contentCaptured=0",
                  controllerClass,
                  className,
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

        unsigned int propertyCount = 0;
        objc_property_t *properties = class_copyPropertyList(
            current, &propertyCount);
        for (unsigned int index = 0;
             index < propertyCount &&
                emitted < MFGetterProbeMaximumQQMetadataRows;
             index += 1) {
            const char *name = property_getName(properties[index]);
            NSString *propertyName = name == NULL ? @"" :
                [NSString stringWithUTF8String:name];
            if (!MFGetterProbeMetadataNameIsRelevant(propertyName)) {
                continue;
            }
            const char *attributes = property_getAttributes(properties[index]);
            NSLog(@"[MeiFlow] conversation-getter-diagnostic event=qq-property controller=%@ owner=%@ property=%@ attributes=%@ privateInvocation=0 fieldRead=0 rawValueLogged=0 identityLogged=0 contentCaptured=0",
                  controllerClass,
                  className,
                  propertyName,
                  attributes == NULL ? @"" :
                    [NSString stringWithUTF8String:attributes]);
            emitted += 1;
        }
        free(properties);
    }
    NSLog(@"[MeiFlow] conversation-getter-diagnostic event=qq-summary controller=%@ emitted=%lu truncated=%d privateInvocation=0 fieldRead=0 navigationMutated=0 storeMutated=0 dockMutated=0 rawValueLogged=0 identityLogged=0 contentCaptured=0",
          controllerClass,
          (unsigned long)emitted,
          emitted >= MFGetterProbeMaximumQQMetadataRows);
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
    self.qqMetadataControllers = [NSMutableSet set];
    self.started = YES;
    [self prepareFingerprintScope];
    NSLog(@"[MeiFlow] conversation-getter-diagnostic event=started platform=%@ bundle=%@ process=%@ version=%@ build=%@ douyinGetterCount=2 qqPrivateInvocation=0 navigationMutated=0 storeMutated=0 dockMutated=0 rawValueLogged=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
          self.platformIdentifier,
          bundleIdentifier,
          processName,
          version,
          build);
}

@end
