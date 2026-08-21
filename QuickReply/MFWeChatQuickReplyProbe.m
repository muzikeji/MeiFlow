#import "MFWeChatQuickReplyProbe.h"
#import "MFQuickReplyTransport.h"
#import "MFWeChatConversationAdapter.h"
#import "MFWeChatQuickReplyPassiveNavigationProbe.h"
#import "MFWeChatSessionInventoryProbe.h"
#import "MFWeChatUnreadEventProbe.h"
#import "MFNativeGlobalTransferObserver.h"

#import <dlfcn.h>
#import <objc/runtime.h>
#import <stdlib.h>
#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

static NSString * const MFWeChatBundleIdentifier = @"com.tencent.xin";

@interface MFWeChatQuickReplyProbe ()

@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) NSUInteger capabilityScanSequence;

@end

@implementation MFWeChatQuickReplyProbe

+ (instancetype)sharedProbe {
    static MFWeChatQuickReplyProbe *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFWeChatQuickReplyProbe new];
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
        @{@"class": @"MMContext", @"selector": @"getService:"},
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
            @"selector": @"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:"
        },
        @{
            @"class": @"MMMsgLogicManager",
            @"selector": @"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:reuse:extraInfo:"
        },
        @{
            @"class": @"MMMsgLogicManager",
            @"selector": @"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:reuse:extraInfo:completion:"
        },
        @{
            @"class": @"MMMsgLogicManager",
            @"selector": @"PushSpecLogicControllerByContact:navigationController:"
        },
        @{
            @"class": @"MMMsgLogicManager",
            @"selector": @"OpenMsgWindowByContact:jumpToLocationNode:reuse:extraInfo:completion:"
        },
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
        NSLog(@"[MeiFlow] quick-reply-probe event=contract scan=%lu class=%@ classAvailable=%@ selector=%@ instanceAvailable=%@ instanceTypes=%@ instanceArgs=%@ instanceOwner=%@ instanceImage=%@ instanceOffsetKnown=%@ instanceOffset=%@ classMethodAvailable=%@ classMethodTypes=%@ classMethodArgs=%@ classMethodOwner=%@ classMethodImage=%@ classMethodOffsetKnown=%@ classMethodOffset=%@ observerOnly=1 privateInvocation=0 contentCaptured=0",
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
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:
            MFWeChatBundleIdentifier]) {
        return;
    }
    @synchronized (self) {
        if (self.started) {
            return;
        }
        self.started = YES;
    }
    [[MFNativeGlobalTransferObserver sharedObserver] start];
    NSDictionary<NSString *, id> *info = NSBundle.mainBundle.infoDictionary;
    NSLog(@"[MeiFlow] quick-reply-probe event=started bundle=%@ version=%@ build=%@ stage=capability-only observerOnly=1 privateInvocation=0 contentCaptured=0",
          NSBundle.mainBundle.bundleIdentifier ?: @"",
          info[@"CFBundleShortVersionString"] ?: @"",
          info[@"CFBundleVersion"] ?: @"");

    __weak typeof(self) weakSelf = self;
    MFWeChatConversationAdapter *conversationAdapter =
        [MFWeChatConversationAdapter sharedAdapter];
    BOOL transportStarted = [MFQuickReplyTransport
        startWeChatClientWithProcessGeneration:
            conversationAdapter.processGenerationIdentifier
        commandHandler:^(NSString *opaqueSessionHandle,
                         MFQuickReplyClientActivationAcknowledgement ack) {
        [conversationAdapter
            activateOpaqueSessionHandle:opaqueSessionHandle
            completion:^(BOOL accepted, NSString *reason) {
            NSString *reasonCode = accepted ?
                MFQuickReplyActivationReasonCompleted :
                ([reason isEqualToString:@"request-in-flight"] ?
                    MFQuickReplyActivationReasonRejected :
                    ([reason hasPrefix:@"settled"] ?
                        MFQuickReplyActivationReasonSettleFailed :
                        MFQuickReplyActivationReasonNativeFailed));
            ack(accepted, reasonCode);
        }];
    }];
    if (transportStarted) {
        [conversationAdapter setQuickReplySnapshotUpdateHandler:^(
            NSDictionary<NSString *, id> *snapshot
        ) {
            NSArray<NSDictionary<NSString *, id> *> *items =
                [snapshot[@"items"] isKindOfClass:NSArray.class] ?
                snapshot[@"items"] : @[];
            uint64_t revision =
                [snapshot[@"revision"] unsignedLongLongValue];
            [MFQuickReplyTransport publishClientSnapshotItems:items
                                                     revision:revision
                                              rebindComplete:
                                                  [snapshot[@"rebindComplete"]
                                                      boolValue]];
        }];
    }
    [self emitCapabilitySnapshot];
    [[MFWeChatQuickReplyPassiveNavigationProbe sharedProbe] start];
    [[MFWeChatSessionInventoryProbe sharedProbe] start];
    [[MFWeChatUnreadEventProbe sharedProbe] start];
    for (NSNumber *delay in @[@1.0, @4.0]) {
        dispatch_after(dispatch_time(
            DISPATCH_TIME_NOW,
            (int64_t)(delay.doubleValue * NSEC_PER_SEC)),
            dispatch_get_main_queue(), ^{
            [weakSelf emitCapabilitySnapshot];
        });
    }
}

@end
