#import "MFWeChatQuickReplyEntry.h"
#import "../../Runtime/MFVerboseLogging.h"
#import "../../Runtime/MFPrivateABI.h"
#import "MFWeChatLocalNotificationIdentityProducer.h"
#import "MFWeChatLiveDisplayProducer.h"
#import "MFWeChatSessionInventory.h"
#import "MFWeChatSourceRelativeRouter.h"
#import "MFWeChatUnreadEvents.h"

#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import <stdlib.h>
#include <string.h>
#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif
#if __has_include(<substrate.h>)
#import <substrate.h>
#else
#endif

static void (*MFWeChatOriginalViewDidAppear)(id, SEL, BOOL);

static void MFWeChatViewDidAppearHook(
    id controller,
    SEL selector,
    BOOL animated
) {
    if (MFWeChatOriginalViewDidAppear != NULL) {
        MFWeChatOriginalViewDidAppear(controller, selector, animated);
    }
    [[MFWeChatLiveDisplayProducer sharedProducer]
        observeViewControllerDidAppear:controller];
    [[MFWeChatSourceRelativeRouter sharedRouter]
        observeViewControllerDidAppear:controller];
}

@interface MFWeChatQuickReplyEntry ()

@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL starting;
@property (nonatomic, assign) NSUInteger capabilityScanSequence;

@end

@implementation MFWeChatQuickReplyEntry

- (MFQuickReplyPlatform)platform {
    return MFQuickReplyPlatformWeChat;
}

+ (instancetype)sharedProbe {
    static MFWeChatQuickReplyEntry *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFWeChatQuickReplyEntry new];
    });
    return probe;
}

static Class MFWeChatProbeDirectMethodOwner(Class candidateClass,
                                             SEL selector) {
    for (Class current = candidateClass;
         current != Nil;
         current = class_getSuperclass(current)) {
        unsigned int methodCount = 0;
        Method *methods = class_copyMethodList(current, &methodCount);
        BOOL found = NO;
        for (unsigned int index = 0; index < methodCount; index += 1) {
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

static NSString *MFWeChatProbeIMPImage(Method method) {
    if (method == NULL) {
        return @"";
    }
    IMP implementation = method_getImplementation(method);
    Dl_info imageInfo = {0};
    if (implementation == NULL ||
        dladdr((const void *)implementation, &imageInfo) == 0 ||
        imageInfo.dli_fname == NULL) {
        return @"";
    }
    NSString *path = [NSString stringWithUTF8String:imageInfo.dli_fname];
    return path.lastPathComponent ?: @"";
}

static const void *MFWeChatProbeNormalizedIMP(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static NSDictionary<NSString *, id> *MFWeChatProbeIMPLocation(
    Method method
) {
    IMP implementation = method == NULL ? NULL :
        method_getImplementation(method);
    const void *normalized = implementation == NULL ? NULL :
        MFWeChatProbeNormalizedIMP(implementation);
    Dl_info imageInfo = {0};
    if (normalized == NULL || dladdr(normalized, &imageInfo) == 0 ||
        imageInfo.dli_fname == NULL || imageInfo.dli_fbase == NULL ||
        (uintptr_t)normalized < (uintptr_t)imageInfo.dli_fbase) {
        return @{@"known": @NO, @"offset": @0};
    }
    return @{
        @"known": @YES,
        @"offset": @((uint64_t)((uintptr_t)normalized -
            (uintptr_t)imageInfo.dli_fbase))
    };
}

static NSDictionary<NSString *, id> *MFWeChatProbeMethodSnapshot(
    Class candidateClass,
    SEL selector,
    BOOL classMethod
) {
    Class lookupClass = classMethod ? object_getClass(candidateClass) :
        candidateClass;
    Method method = classMethod ? class_getClassMethod(candidateClass, selector) :
        class_getInstanceMethod(candidateClass, selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    Class owner = method == NULL ? Nil :
        MFWeChatProbeDirectMethodOwner(lookupClass, selector);
    NSDictionary<NSString *, id> *location =
        MFWeChatProbeIMPLocation(method);
    return @{
        @"available": @(method != NULL),
        @"types": types == NULL ? @"" :
            [NSString stringWithUTF8String:types],
        @"argumentCount": @(method == NULL ? 0 :
            method_getNumberOfArguments(method)),
        @"ownerRuntimeClass": owner == Nil ? @"" :
            NSStringFromClass(owner),
        @"implementationImage": MFWeChatProbeIMPImage(method),
        @"implementationOffsetKnown": location[@"known"],
        @"implementationOffset": location[@"offset"]
    };
}

static NSArray<NSDictionary<NSString *, NSString *> *> *
MFWeChatProbeCandidateContracts(void) {
    return @[
        @{@"class": @"MMServiceCenter", @"selector": @"defaultCenter"},
        @{@"class": @"MMServiceCenter", @"selector": @"getService:"},
        // Context-root discovery is metadata-only. These candidates are
        // intentionally not invoked here; the inventory probe must first
        // validate owner, type, image, and returned object class.
        @{@"class": @"MMServiceCenter", @"selector": @"initWithContext:"},
        @{@"class": @"MMContextManager", @"selector": @"defaultManager"},
        @{@"class": @"MMContextManager", @"selector": @"activeUserContext"},
        @{@"class": @"MMContextManager", @"selector": @"allContexts"},
        @{@"class": @"MMContextManager", @"selector": @"contextByUin:"},
        @{@"class": @"MMContext", @"selector": @"getService:"},
        @{@"class": @"MMContext", @"selector": @"currentContext"},
        @{@"class": @"MMContext", @"selector": @"lastContext"},
        @{@"class": @"MMContext", @"selector": @"rootContext"},
        @{@"class": @"MMContext", @"selector": @"activeUserContext"},
        @{@"class": @"MMContext", @"selector": @"serviceCenter"},
        @{@"class": @"MMContext", @"selector": @"mainController"},
        @{@"class": @"MMServiceWrapper", @"selector": @"GetSessionCount"},
        @{@"class": @"MMServiceWrapper", @"selector": @"GetSessionAtIndex:"},
        @{@"class": @"MMServiceWrapper", @"selector": @"methodSignatureForSelector:"},
        @{@"class": @"MMServiceWrapper", @"selector": @"forwardInvocation:"},
        @{@"class": @"MMNewSessionMgr", @"selector": @"GetSessionCount"},
        @{@"class": @"MMNewSessionMgr", @"selector": @"GetSessionAtIndex:"},
        @{@"class": @"MMNewSessionMgr", @"selector": @"GetSessionByUserName:"},
        @{@"class": @"MMNewSessionMgr", @"selector": @"GetSessionIndexByUserName:"},
        @{@"class": @"MMNewSessionMgr", @"selector": @"getUnreadCountInSession:"},
        @{@"class": @"MMNewSessionMgr", @"selector": @"SetActiveSession:"},
        @{
            @"class": @"MMNewSessionMgr",
            @"selector": @"p_notifyNewMsg:withNotifyFlag:"
        },
        @{
            @"class": @"MMNewSessionMgr",
            @"selector": @"OnAddMsgListForSession:NotifyUsrName:"
        },
        @{
            @"class": @"MMNewSessionMgr",
            @"selector": @"ChangeSessionUnReadCount:to:"
        },
        @{@"class": @"MMNewSessionMgr", @"selector": @"OnUnReadCountChange:"},
        @{
            @"class": @"MMNewSessionMgr",
            @"selector": @"AddOrModifySession:targetContactUserName:withNotifyFlag:immediateRefresh:"
        },
        @{
            @"class": @"MainFrameLogicController",
            @"selector": @"onSessionChanged:"
        },
        @{
            @"class": @"MainPluginReporter",
            @"selector": @"onNewMsgArriving:NotifyFlag:"
        },
        @{
            @"class": @"QuickReplyMsgMgr",
            @"selector": @"onNewMsgArriving:NotifyFlag:"
        },
        @{@"class": @"CContactMgr", @"selector": @"getContactByName:"},
        @{
            @"class": @"MMMsgLogicManager",
            @"selector": @"PushOtherBaseMsgControllerByContact:navigationController:animated:"
        },
        @{@"class": @"BaseMsgContentViewController", @"selector": @"GetContact"},
        @{@"class": @"BaseMsgContentViewController", @"selector": @"viewDidAppear:"},
        @{@"class": @"NewMainFrameViewController", @"selector": @"viewDidAppear:"}
    ];
}

- (void)emitCapabilitySnapshot {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self emitCapabilitySnapshot];
        });
        return;
    }
    self.capabilityScanSequence += 1;
    NSUInteger scanSequence = self.capabilityScanSequence;
    for (NSDictionary<NSString *, NSString *> *candidate in
            MFWeChatProbeCandidateContracts()) {
        NSString *className = candidate[@"class"] ?: @"";
        NSString *selectorName = candidate[@"selector"] ?: @"";
        Class candidateClass = NSClassFromString(className);
        SEL selector = NSSelectorFromString(selectorName);
        NSDictionary<NSString *, id> *instanceSnapshot =
            candidateClass == Nil ? @{} :
                MFWeChatProbeMethodSnapshot(candidateClass, selector, NO);
        NSDictionary<NSString *, id> *classSnapshot =
            candidateClass == Nil ? @{} :
                MFWeChatProbeMethodSnapshot(candidateClass, selector, YES);
        MFVerboseLog(@"[MeiFlow] quick-reply-probe event=contract scan=%lu class=%@ classAvailable=%@ selector=%@ instanceAvailable=%@ instanceTypes=%@ instanceArgs=%@ instanceOwner=%@ instanceImage=%@ instanceOffsetKnown=%@ instanceOffset=%@ classMethodAvailable=%@ classMethodTypes=%@ classMethodArgs=%@ classMethodOwner=%@ classMethodImage=%@ classMethodOffsetKnown=%@ classMethodOffset=%@ observerOnly=1 privateInvocation=0 contentCaptured=0",
              (unsigned long)scanSequence,
              className,
              candidateClass == Nil ? @NO : @YES,
              selectorName,
              instanceSnapshot[@"available"] ?: @NO,
              instanceSnapshot[@"types"] ?: @"",
              instanceSnapshot[@"argumentCount"] ?: @0,
              instanceSnapshot[@"ownerRuntimeClass"] ?: @"",
              instanceSnapshot[@"implementationImage"] ?: @"",
              instanceSnapshot[@"implementationOffsetKnown"] ?: @NO,
              instanceSnapshot[@"implementationOffset"] ?: @0,
              classSnapshot[@"available"] ?: @NO,
              classSnapshot[@"types"] ?: @"",
              classSnapshot[@"argumentCount"] ?: @0,
              classSnapshot[@"ownerRuntimeClass"] ?: @"",
              classSnapshot[@"implementationImage"] ?: @"",
              classSnapshot[@"implementationOffsetKnown"] ?: @NO,
              classSnapshot[@"implementationOffset"] ?: @0);
    }
}


- (void)start {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self start];
        });
        return;
    }
    if (!MFQuickReplyCurrentProcessMatchesPlatform(
            MFQuickReplyPlatformWeChat)) {
        return;
    }
    // Local notifications posted while WeChat runs get the identity envelope
    // even if the live-display producer below is not ready yet.
    [MFWeChatLocalNotificationIdentityProducer installIfPossible];
    @synchronized (self) {
        if (self.started || self.starting) {
            return;
        }
        self.starting = YES;
    }

    BOOL producerStarted = [[MFWeChatLiveDisplayProducer sharedProducer] start];
    if (!producerStarted) {
        @synchronized (self) {
            self.starting = NO;
            self.started = NO;
        }
        NSLog(@"[MeiFlow] quick-reply-probe event=start-rejected reason=producer-not-ready retryable=1 processIdentity=1 identityLogged=0 contentCaptured=0");
        return;
    }
    @synchronized (self) {
        self.starting = NO;
        self.started = YES;
    }
    NSLog(@"[MeiFlow] quick-reply-probe event=started processIdentity=1 capabilityDiscovery=started versionRead=0 stage=runtime-observer observerOnly=0 privateInvocation=1 contentCaptured=0");

    [self emitCapabilitySnapshot];
    Class controllerClass = UIViewController.class;
    SEL didAppear = @selector(viewDidAppear:);
    Method didAppearMethod = class_getInstanceMethod(
        controllerClass, didAppear);
    const char *didAppearTypes = didAppearMethod == NULL ? NULL :
        method_getTypeEncoding(didAppearMethod);
    BOOL observerHookReady = didAppearMethod != NULL &&
        didAppearTypes != NULL &&
        strcmp(didAppearTypes, "v20@0:8B16") == 0;
    if (observerHookReady && MFWeChatOriginalViewDidAppear == NULL) {
        MFPrivateABIInstallHook(@"wechat-quick-reply-entry", controllerClass, didAppear,
            (IMP)MFWeChatViewDidAppearHook,
            (IMP *)&MFWeChatOriginalViewDidAppear);
    }
    BOOL observerInstalled = MFWeChatOriginalViewDidAppear != NULL;
    [[MFWeChatSourceRelativeRouter sharedRouter]
        setControllerObserverReady:observerInstalled && observerHookReady];
    NSLog(@"[MeiFlow] quick-reply-probe event=visible-controller-hook installed=%d signatureExact=%d scope=UIViewController-viewDidAppear sourceReturnObserved=1 liveSelectionObserved=1 versionRead=0 identityLogged=0 contentCaptured=0",
          observerInstalled, observerHookReady);
    [[MFWeChatSessionInventory sharedProbe] start];
    [[MFWeChatUnreadEvents sharedProbe] start];
}

@end
