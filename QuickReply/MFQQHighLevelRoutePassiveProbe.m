#import "MFQQHighLevelRoutePassiveProbe.h"

#import "MFABICapabilityResolver.h"

#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

#if __has_include(<substrate.h>)
#import <substrate.h>
#else
extern void MSHookMessageEx(Class _class, SEL message, IMP hook, IMP *old);
#endif

typedef void (*MFQQRouteTwoObjectIMP)(id, SEL, id, id);
typedef void (*MFQQRouteThreeObjectIMP)(id, SEL, id, id, id);
typedef void (*MFQQRouteIntObjectIMP)(Class, SEL, int32_t, id);
typedef void (*MFQQRouteIntThreeObjectIMP)(Class, SEL, int32_t, id, id, id);

static MFQQRouteTwoObjectIMP MFQQRouteOriginalWEC2C;
static MFQQRouteTwoObjectIMP MFQQRouteOriginalWEGeneric;
static MFQQRouteThreeObjectIMP MFQQRouteOriginalWEUid;
static MFQQRouteIntObjectIMP MFQQRouteOriginalGroupInternal;
static MFQQRouteIntObjectIMP MFQQRouteOriginalGroupPeerUin;
static MFQQRouteIntObjectIMP MFQQRouteOriginalGroupPeerUid;
static MFQQRouteIntThreeObjectIMP MFQQRouteOriginalGroupNavigate;

static const void *MFQQRouteNormalizedIMP(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static BOOL MFQQRouteIMPEqual(IMP left, IMP right) {
    return left != NULL && right != NULL &&
        MFQQRouteNormalizedIMP(left) == MFQQRouteNormalizedIMP(right);
}

static IMP MFQQRouteResolve(NSString *className,
                            NSString *selectorName,
                            BOOL classMethod,
                            NSString *types,
                            NSUInteger arguments,
                            NSUInteger diagnosticOffset) {
    IMP implementation = NULL;
    (void)MFABICapabilityResolve(
        className, selectorName, classMethod, className, types, arguments,
        @"QQ", MFABICapabilityImagePolicyExact, @(diagnosticOffset),
        &implementation);
    return implementation;
}

@interface MFQQHighLevelRoutePassiveProbe ()
@property (nonatomic, assign) BOOL installAttempted;
@property (nonatomic, assign) uint64_t invocationSequence;
@property (nonatomic, copy, nullable) NSString *pendingCandidate;
@property (nonatomic, assign) uint64_t pendingSequence;
@property (nonatomic, strong, nullable) NSDate *pendingExpiration;
- (void)noteInvocation:(NSString *)candidate
               receiver:(id)receiver
              arguments:(NSArray *)arguments;
@end

static NSString *MFQQRouteWECandidate(SEL selector) {
    if (selector == NSSelectorFromString(
            @"jumpToNTC2CAIOViewControllerWithUin:nick:")) {
        return @"we-c2c";
    }
    if (selector == NSSelectorFromString(
            @"jumpToNTAIOViewControllerWithUin:nick:")) {
        return @"we-generic";
    }
    return @"we-uid-uin";
}

static void MFQQRouteWEHook(id receiver, SEL selector, id first, id second) {
    [[MFQQHighLevelRoutePassiveProbe sharedProbe]
        noteInvocation:MFQQRouteWECandidate(selector)
             receiver:receiver
            arguments:@[first ?: NSNull.null, second ?: NSNull.null]];
    MFQQRouteTwoObjectIMP original = selector == NSSelectorFromString(
        @"jumpToNTC2CAIOViewControllerWithUin:nick:") ?
        MFQQRouteOriginalWEC2C : MFQQRouteOriginalWEGeneric;
    if (original != NULL) {
        original(receiver, selector, first, second);
    }
}

static void MFQQRouteWEUidHook(id receiver, SEL selector,
                               id uid, id uin, id nick) {
    [[MFQQHighLevelRoutePassiveProbe sharedProbe]
        noteInvocation:@"we-uid-uin"
             receiver:receiver
            arguments:@[uid ?: NSNull.null, uin ?: NSNull.null,
                        nick ?: NSNull.null]];
    if (MFQQRouteOriginalWEUid != NULL) {
        MFQQRouteOriginalWEUid(receiver, selector, uid, uin, nick);
    }
}

static NSString *MFQQRouteGroupCandidate(SEL selector) {
    if (selector == NSSelectorFromString(
            @"_openPeerAIOInternalWithChatType:peerUid:")) {
        return @"group-internal";
    }
    if (selector == NSSelectorFromString(@"openPeerAIO:peerUin:")) {
        return @"group-peer-uin";
    }
    return @"group-peer-uid";
}

static void MFQQRouteGroupHook(Class receiver, SEL selector,
                               int32_t chatType, id peer) {
    [[MFQQHighLevelRoutePassiveProbe sharedProbe]
        noteInvocation:MFQQRouteGroupCandidate(selector)
             receiver:receiver
            arguments:@[@(chatType), peer ?: NSNull.null]];
    MFQQRouteIntObjectIMP original = NULL;
    if (selector == NSSelectorFromString(
            @"_openPeerAIOInternalWithChatType:peerUid:")) {
        original = MFQQRouteOriginalGroupInternal;
    } else if (selector == NSSelectorFromString(@"openPeerAIO:peerUin:")) {
        original = MFQQRouteOriginalGroupPeerUin;
    } else {
        original = MFQQRouteOriginalGroupPeerUid;
    }
    if (original != NULL) {
        original(receiver, selector, chatType, peer);
    }
}

static void MFQQRouteGroupNavigateHook(Class receiver, SEL selector,
                                       int32_t chatType, id peerUid,
                                       id msgSeq, id msgRandom) {
    [[MFQQHighLevelRoutePassiveProbe sharedProbe]
        noteInvocation:@"group-navigate"
             receiver:receiver
            arguments:@[@(chatType), peerUid ?: NSNull.null,
                        msgSeq ?: NSNull.null, msgRandom ?: NSNull.null]];
    if (MFQQRouteOriginalGroupNavigate != NULL) {
        MFQQRouteOriginalGroupNavigate(
            receiver, selector, chatType, peerUid, msgSeq, msgRandom);
    }
}

@implementation MFQQHighLevelRoutePassiveProbe

+ (instancetype)sharedProbe {
    static MFQQHighLevelRoutePassiveProbe *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFQQHighLevelRoutePassiveProbe new];
    });
    return probe;
}

- (void)installIfPossible {
    NSAssert(NSThread.isMainThread,
             @"QQ route passive hooks install on the main thread.");
    if (self.installAttempted) {
        return;
    }
    self.installAttempted = YES;
    Class weClass = NSClassFromString(@"WECommonService");
    Class groupClass = NSClassFromString(@"GroupAIAtomComponentService");
    IMP shared = MFQQRouteResolve(@"WECommonService", @"sharedInstance", YES,
                                  @"@16@0:8", 2, 311478416);

    struct {
        __unsafe_unretained NSString *selectorName;
        __unsafe_unretained NSString *types;
        NSUInteger arguments;
        NSUInteger offset;
        IMP hook;
        IMP *original;
    } weDescriptors[] = {
        {@"jumpToNTC2CAIOViewControllerWithUin:nick:", @"v32@0:8@16@24",
         4, 311480076, (IMP)MFQQRouteWEHook,
         (IMP *)&MFQQRouteOriginalWEC2C},
        {@"jumpToNTAIOViewControllerWithUin:nick:", @"v32@0:8@16@24",
         4, 311480080, (IMP)MFQQRouteWEHook,
         (IMP *)&MFQQRouteOriginalWEGeneric},
        {@"jumpToNTAIOViewControllerWithUid:uin:nick:",
         @"v40@0:8@16@24@32", 5, 311480084,
         (IMP)MFQQRouteWEUidHook, (IMP *)&MFQQRouteOriginalWEUid},
    };
    NSUInteger weInstalled = 0;
    for (NSUInteger index = 0;
         index < sizeof(weDescriptors) / sizeof(weDescriptors[0]);
         index += 1) {
        SEL selector = NSSelectorFromString(weDescriptors[index].selectorName);
        IMP admitted = MFQQRouteResolve(
            @"WECommonService", weDescriptors[index].selectorName, NO,
            weDescriptors[index].types, weDescriptors[index].arguments,
            weDescriptors[index].offset);
        if (weClass == Nil || admitted == NULL) {
            continue;
        }
        MSHookMessageEx(weClass, selector, weDescriptors[index].hook,
                        weDescriptors[index].original);
        weInstalled += MFQQRouteIMPEqual(
            *weDescriptors[index].original, admitted);
    }

    struct {
        __unsafe_unretained NSString *selectorName;
        __unsafe_unretained NSString *types;
        NSUInteger arguments;
        NSUInteger offset;
        IMP hook;
        IMP *original;
    } groupDescriptors[] = {
        {@"_openPeerAIOInternalWithChatType:peerUid:", @"v28@0:8i16@20",
         4, 212378588, (IMP)MFQQRouteGroupHook,
         (IMP *)&MFQQRouteOriginalGroupInternal},
        {@"openPeerAIO:peerUin:", @"v28@0:8i16@20", 4, 212377284,
         (IMP)MFQQRouteGroupHook, (IMP *)&MFQQRouteOriginalGroupPeerUin},
        {@"openPeerAIOWithUid:peerUid:", @"v28@0:8i16@20", 4, 212377832,
         (IMP)MFQQRouteGroupHook, (IMP *)&MFQQRouteOriginalGroupPeerUid},
        {@"navigateToMessageWithUid:peerUid:msgSeq:msgRandom:",
         @"v44@0:8i16@20@28@36", 6, 212377836,
         (IMP)MFQQRouteGroupNavigateHook,
         (IMP *)&MFQQRouteOriginalGroupNavigate},
    };
    NSUInteger groupInstalled = 0;
    Class groupMetaClass = object_getClass(groupClass);
    for (NSUInteger index = 0;
         index < sizeof(groupDescriptors) / sizeof(groupDescriptors[0]);
         index += 1) {
        SEL selector = NSSelectorFromString(
            groupDescriptors[index].selectorName);
        IMP admitted = MFQQRouteResolve(
            @"GroupAIAtomComponentService",
            groupDescriptors[index].selectorName, YES,
            groupDescriptors[index].types, groupDescriptors[index].arguments,
            groupDescriptors[index].offset);
        if (groupMetaClass == Nil || admitted == NULL) {
            continue;
        }
        MSHookMessageEx(groupMetaClass, selector,
                        groupDescriptors[index].hook,
                        groupDescriptors[index].original);
        groupInstalled += MFQQRouteIMPEqual(
            *groupDescriptors[index].original, admitted);
    }
    NSLog(@"[MeiFlow] qq-high-level-route-passive event=installed we=%lu group=%lu sharedGetterAdmitted=%d metadataEvidence=195 manualAppRoute=1 argumentsLogged=0 selectorInvokedByProbe=0 receiverRead=0 navigationMutated=0 identityLogged=0",
          (unsigned long)weInstalled, (unsigned long)groupInstalled,
          shared != NULL);
}

- (void)noteInvocation:(NSString *)candidate
               receiver:(id)receiver
              arguments:(NSArray *)arguments {
    @synchronized (self) {
        self.invocationSequence += 1;
        self.pendingCandidate = candidate;
        self.pendingSequence = self.invocationSequence;
        self.pendingExpiration = [NSDate dateWithTimeIntervalSinceNow:3.0];
    }
    NSMutableArray<NSString *> *classes = [NSMutableArray array];
    for (id argument in arguments) {
        [classes addObject:argument == NSNull.null ? @"" :
            NSStringFromClass([argument class])];
    }
    NSLog(@"[MeiFlow] qq-high-level-route-passive event=invoked candidate=%@ sequence=%llu receiverClass=%@ argumentCount=%lu argumentClasses=%@ main=%d manualAppRoute=1 argumentsLogged=0 selectorInvokedByProbe=0 receiverRead=0 navigationMutated=0 identityLogged=0",
          candidate, (unsigned long long)self.pendingSequence,
          receiver == nil ? @"" : NSStringFromClass([receiver class]),
          (unsigned long)arguments.count, classes, NSThread.isMainThread);
}

- (void)observeViewControllerDidAppear:(UIViewController *)controller {
    NSString *candidate = nil;
    uint64_t sequence = 0;
    @synchronized (self) {
        if (self.pendingCandidate.length == 0 ||
            [self.pendingExpiration timeIntervalSinceNow] <= 0.0) {
            self.pendingCandidate = nil;
            self.pendingExpiration = nil;
            return;
        }
        candidate = self.pendingCandidate;
        sequence = self.pendingSequence;
    }
    UIViewController *top = controller.navigationController.topViewController;
    NSLog(@"[MeiFlow] qq-high-level-route-passive event=appeared candidate=%@ sequence=%llu controllerClass=%@ topClass=%@ navigationDepth=%lu viewInWindow=%d manualAppRoute=1 argumentsLogged=0 selectorInvokedByProbe=0 receiverRead=0 navigationMutated=0 identityLogged=0",
          candidate, (unsigned long long)sequence,
          NSStringFromClass(controller.class),
          top == nil ? @"" : NSStringFromClass(top.class),
          (unsigned long)controller.navigationController.viewControllers.count,
          controller.viewIfLoaded.window != nil);
}

@end
