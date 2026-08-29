#import "MFWeChatUnreadEventProbe.h"
#import "MFABICapabilityResolver.h"
#import "MFQuickReplyPlatform.h"
#import "MFWeChatConversationAdapter.h"

#import <dlfcn.h>
#import <objc/runtime.h>
#import <stdatomic.h>
#import <stdint.h>
#import <stdlib.h>
#import <string.h>

#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

#if __has_include(<substrate.h>)
#import <substrate.h>
#else
extern void MSHookMessageEx(Class _class,
                            SEL message,
                            IMP hook,
                            IMP *old);
#endif

static NSString * const MFUnreadEventClassName = @"MMNewSessionMgr";
static const char * const MFUnreadNotifyNewMsgTypes =
    "v32@0:8@16q24";
static const char * const MFUnreadCountChangeTypes =
    "v24@0:8@16";
static uintptr_t const MFUnreadNotifyNewMsgOffset = 64870864;
static uintptr_t const MFUnreadCountChangeOffset = 64941972;
static NSTimeInterval const MFUnreadEventInstallDelay = 1.0;

typedef void (*MFUnreadNotifyNewMsgIMP)(id, SEL, id, int64_t);
typedef void (*MFUnreadCountChangeIMP)(id, SEL, id);

static _Atomic(MFUnreadNotifyNewMsgIMP)
    MFUnreadOriginalNotifyNewMsg = NULL;
static _Atomic(MFUnreadCountChangeIMP)
    MFUnreadOriginalCountChange = NULL;
static _Atomic(BOOL) MFUnreadNotifyAdmission = NO;
static _Atomic(BOOL) MFUnreadCountAdmission = NO;
static _Atomic(uint64_t) MFUnreadEventSequence = 0;

@interface MFWeChatUnreadEventProbe ()
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL notifyNewMsgHookInstalled;
@property (nonatomic, assign) BOOL unreadCountHookInstalled;
@end

static BOOL MFUnreadEventHostMatches(void) {
    return MFQuickReplyCurrentProcessMatchesPlatform(
        MFQuickReplyPlatformWeChat);
}

static Class MFUnreadDirectMethodOwner(Class cls, SEL selector) {
    for (Class current = cls; current != Nil;
         current = class_getSuperclass(current)) {
        unsigned int count = 0;
        Method *methods = class_copyMethodList(current, &count);
        BOOL found = NO;
        for (unsigned int index = 0; index < count; index += 1) {
            if (method_getName(methods[index]) == selector) {
                found = YES;
                break;
            }
        }
        free(methods);
        if (found) {
            return current;
        }
    }
    return Nil;
}

static const void *MFUnreadNormalizedIMP(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static BOOL MFUnreadMethodContract(Class cls,
                                   SEL selector,
                                   const char *expectedTypes,
                                   unsigned int expectedArguments,
                                   uintptr_t expectedOffset,
                                   IMP *implementationOut) {
    Method method = class_getInstanceMethod(cls, selector);
    const char *types = method == NULL ? NULL :
        method_getTypeEncoding(method);
    IMP implementation = method == NULL ? NULL :
        method_getImplementation(method);
    Class owner = method == NULL ? Nil :
        MFUnreadDirectMethodOwner(cls, selector);
    const void *normalized = implementation == NULL ? NULL :
        MFUnreadNormalizedIMP(implementation);
    Dl_info imageInfo = {0};
    BOOL locationKnown = normalized != NULL &&
        dladdr(normalized, &imageInfo) != 0 &&
        imageInfo.dli_fname != NULL && imageInfo.dli_fbase != NULL &&
        (uintptr_t)normalized >= (uintptr_t)imageInfo.dli_fbase;
    NSString *image = locationKnown ?
        [NSString stringWithUTF8String:imageInfo.dli_fname].lastPathComponent :
        @"";
    uintptr_t offset = locationKnown ?
        (uintptr_t)normalized - (uintptr_t)imageInfo.dli_fbase : 0;
    BOOL accepted = cls != Nil && method != NULL && types != NULL &&
        strcmp(types, expectedTypes) == 0 &&
        method_getNumberOfArguments(method) == expectedArguments &&
        owner == cls && implementation != NULL &&
        [image isEqualToString:@"WeChat"] &&
        offset == expectedOffset;
    if (implementationOut != NULL) {
        *implementationOut = accepted ? implementation : NULL;
    }
    return accepted;
}

static void MFUnreadEmitCapability190Shadow(
    NSString *selectorName,
    NSString *expectedTypes,
    NSUInteger expectedArgumentCount,
    NSNumber *diagnosticExpectedOffset
) {
    NSDictionary<NSString *, id> *capability = MFABICapabilityResolve(
        @"MMNewSessionMgr", selectorName, NO, @"MMNewSessionMgr",
        expectedTypes, expectedArgumentCount, @"WeChat",
        MFABICapabilityImagePolicyExact, diagnosticExpectedOffset, NULL);
    NSLog(@"[MeiFlow] abi-capability-190 event=shadow platform=wechat surface=unread class=%@ selector=%@ classMethod=%@ expectedOwner=%@ directOwner=%@ ownerNameMatches=%@ ownerIdentityMatches=%@ expectedTypes=%@ types=%@ typesMatch=%@ expectedArguments=%@ arguments=%@ argumentsMatch=%@ expectedImage=%@ image=%@ imagePolicy=%@ imageResolved=%@ imageMatches=%@ directImplementationPresent=%@ dispatchImplementationPresent=%@ directDispatchMatches=%@ diagnosticExpectedOffsetPresent=%@ diagnosticExpectedOffset=%@ offsetKnown=%@ offset=%@ offsetMatches=%@ offsetDiagnosticOnly=1 admitted=%@ reason=%@ metadataOnly=1 privateInvocation=0 receiverRead=0 getterInvoked=0 impCalled=0 resultConsumedByProduction=0 behaviorMutated=0 hookInstalled=0 hookAdmissionMutated=0 snapshotPublished=0 activationMutated=0 navigationMutated=0 storeMutated=0 dockInteractionMutated=0 transportMutated=0",
          capability[@"class"], capability[@"selector"],
          capability[@"classMethod"], capability[@"expectedOwner"],
          capability[@"directOwner"], capability[@"ownerNameMatches"],
          capability[@"ownerIdentityMatches"], capability[@"expectedTypes"],
          capability[@"types"], capability[@"typesMatch"],
          capability[@"expectedArguments"], capability[@"arguments"],
          capability[@"argumentsMatch"], capability[@"expectedImage"],
          capability[@"image"], capability[@"imagePolicy"],
          capability[@"imageResolved"], capability[@"imageMatches"],
          capability[@"directImplementationPresent"],
          capability[@"dispatchImplementationPresent"],
          capability[@"directDispatchMatches"],
          capability[@"diagnosticExpectedOffsetPresent"],
          capability[@"diagnosticExpectedOffset"], capability[@"offsetKnown"],
          capability[@"offset"], capability[@"offsetMatches"],
          capability[@"admitted"], capability[@"reason"]);
}

static void MFUnreadEmitEvent(NSString *source,
                              BOOL argumentPresent,
                              BOOL mainThread) {
    uint64_t sequence = atomic_fetch_add_explicit(
        &MFUnreadEventSequence,
        1,
        memory_order_relaxed) + 1;
    if (sequence <= 128) {
        NSLog(@"[MeiFlow] quick-reply-unread-event event=observed source=%@ sequence=%llu main=%d argumentPresent=%d originalCalled=1 debounceRequested=1 argumentRead=0 identityLogged=0 unreadCountsLogged=0 contentCaptured=0",
              source,
              (unsigned long long)sequence,
              mainThread,
              argumentPresent);
    }
    [[MFWeChatConversationAdapter sharedAdapter]
        noteForegroundUnreadStateMayHaveChanged];
}

static void MFUnreadHookNotifyNewMsg(id receiver,
                                     SEL selector,
                                     id messageObject,
                                     int64_t notifyFlag) {
    MFUnreadNotifyNewMsgIMP original = atomic_load_explicit(
        &MFUnreadOriginalNotifyNewMsg,
        memory_order_acquire);
    if (original != NULL) {
        original(receiver, selector, messageObject, notifyFlag);
    }
    if (atomic_load_explicit(&MFUnreadNotifyAdmission,
                             memory_order_acquire)) {
        MFUnreadEmitEvent(@"notify-new-msg",
                          messageObject != nil,
                          NSThread.isMainThread);
    }
}

static void MFUnreadHookCountChange(id receiver,
                                    SEL selector,
                                    id changeObject) {
    MFUnreadCountChangeIMP original = atomic_load_explicit(
        &MFUnreadOriginalCountChange,
        memory_order_acquire);
    if (original != NULL) {
        original(receiver, selector, changeObject);
    }
    if (atomic_load_explicit(&MFUnreadCountAdmission,
                             memory_order_acquire)) {
        MFUnreadEmitEvent(@"unread-count-change",
                          changeObject != nil,
                          NSThread.isMainThread);
    }
}

@implementation MFWeChatUnreadEventProbe

+ (instancetype)sharedProbe {
    static MFWeChatUnreadEventProbe *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFWeChatUnreadEventProbe new];
    });
    return probe;
}

- (BOOL)installNotifyNewMsgHookForClass:(Class)cls {
    SEL selector = NSSelectorFromString(@"p_notifyNewMsg:withNotifyFlag:");
    IMP implementation = NULL;
    if (!MFUnreadMethodContract(
            cls,
            selector,
            MFUnreadNotifyNewMsgTypes,
            4,
            MFUnreadNotifyNewMsgOffset,
            &implementation)) {
        return NO;
    }
    atomic_store_explicit(
        &MFUnreadOriginalNotifyNewMsg,
        (MFUnreadNotifyNewMsgIMP)(void *)implementation,
        memory_order_release);
    IMP original = NULL;
    MSHookMessageEx(cls, selector, (IMP)MFUnreadHookNotifyNewMsg, &original);
    if (original != NULL) {
        atomic_store_explicit(
            &MFUnreadOriginalNotifyNewMsg,
            (MFUnreadNotifyNewMsgIMP)(void *)original,
            memory_order_release);
    }
    Method installed = class_getInstanceMethod(cls, selector);
    BOOL verified = installed != NULL &&
        method_getImplementation(installed) == (IMP)MFUnreadHookNotifyNewMsg &&
        original == implementation;
    atomic_store_explicit(&MFUnreadNotifyAdmission,
                          verified,
                          memory_order_release);
    return verified;
}

- (BOOL)installUnreadCountHookForClass:(Class)cls {
    SEL selector = NSSelectorFromString(@"OnUnReadCountChange:");
    IMP implementation = NULL;
    if (!MFUnreadMethodContract(
            cls,
            selector,
            MFUnreadCountChangeTypes,
            3,
            MFUnreadCountChangeOffset,
            &implementation)) {
        return NO;
    }
    atomic_store_explicit(
        &MFUnreadOriginalCountChange,
        (MFUnreadCountChangeIMP)(void *)implementation,
        memory_order_release);
    IMP original = NULL;
    MSHookMessageEx(cls, selector, (IMP)MFUnreadHookCountChange, &original);
    if (original != NULL) {
        atomic_store_explicit(
            &MFUnreadOriginalCountChange,
            (MFUnreadCountChangeIMP)(void *)original,
            memory_order_release);
    }
    Method installed = class_getInstanceMethod(cls, selector);
    BOOL verified = installed != NULL &&
        method_getImplementation(installed) == (IMP)MFUnreadHookCountChange &&
        original == implementation;
    atomic_store_explicit(&MFUnreadCountAdmission,
                          verified,
                          memory_order_release);
    return verified;
}

- (void)installHooks {
    if (!NSThread.isMainThread || !MFUnreadEventHostMatches()) {
        return;
    }
    Class cls = NSClassFromString(MFUnreadEventClassName);
    self.notifyNewMsgHookInstalled =
        [self installNotifyNewMsgHookForClass:cls];
    self.unreadCountHookInstalled =
        [self installUnreadCountHookForClass:cls];
    NSLog(@"[MeiFlow] quick-reply-unread-event event=install-finished classAvailable=%d notifyNewMsgInstalled=%d unreadCountInstalled=%d notifyTypes=%s notifyArgs=4 notifyOffset=%llu unreadTypes=%s unreadArgs=3 unreadOffset=%llu argumentRead=0 identityLogged=0 unreadCountsLogged=0 contentCaptured=0",
          cls != Nil,
          self.notifyNewMsgHookInstalled,
          self.unreadCountHookInstalled,
          MFUnreadNotifyNewMsgTypes,
          (unsigned long long)MFUnreadNotifyNewMsgOffset,
          MFUnreadCountChangeTypes,
          (unsigned long long)MFUnreadCountChangeOffset);
}

- (void)start {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self start];
        });
        return;
    }
    if (self.started || !MFUnreadEventHostMatches()) {
        return;
    }
    self.started = YES;
    MFUnreadEmitCapability190Shadow(
        @"p_notifyNewMsg:withNotifyFlag:", @"v32@0:8@16q24", 4,
        @(MFUnreadNotifyNewMsgOffset));
    MFUnreadEmitCapability190Shadow(
        @"OnUnReadCountChange:", @"v24@0:8@16", 3,
        @(MFUnreadCountChangeOffset));
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MFUnreadEventInstallDelay * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        [weakSelf installHooks];
    });
}

@end
