#import "MFNativeGlobalTransferObserver.h"

#import "MFObservedPlatformQuickReplyProbe.h"
#import "MFWeChatQuickReplyPassiveNavigationProbe.h"

#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#include <string.h>
#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif
#if __has_include(<substrate.h>)
#import <substrate.h>
#else
extern void MSHookMessageEx(Class _class, SEL message, IMP hook, IMP *old);
#endif

static NSString * const MFNativeWeChatBundle = @"com.tencent.xin";
static NSString * const MFNativeWeChatVersion = @"8.0.75";
static NSString * const MFNativeWeChatBuild = @"8.0.75.33";
static NSString * const MFNativeQQBundle = @"com.tencent.mqq";
static NSString * const MFNativeQQVersion = @"9.3.35";
static NSString * const MFNativeQQBuild = @"9.3.35.609";

typedef void (*MFNativeTwoObjectIMP)(id, SEL, id, id);
typedef void (*MFNativeWeChatMessageIMP)(id, SEL, id, id, BOOL, BOOL, id, id);
typedef void (*MFNativeWeChatReuseMessageIMP)(id, SEL, id, id, BOOL, BOOL,
                                               BOOL, id, id);
typedef void (*MFNativeWeChatMoveTabIMP)(id, SEL, int64_t, BOOL, id);
typedef void (*MFNativeOneObjectIMP)(id, SEL, id);
typedef BOOL (*MFNativeQQCanJumpIMP)(id, SEL, id);
typedef BOOL (*MFNativeQQCanJumpGroupIMP)(id, SEL, id, BOOL);
typedef void (*MFNativeQQJumpIMP)(id, SEL, id, uint64_t);
typedef void (*MFNativeQQJumpBodyIMP)(id, SEL, id, uint64_t, id);
typedef void (*MFNativeQQJumpInfoIMP)(id, SEL, id, uint64_t, id, id);
typedef void (*MFNativeQQGroupJumpIMP)(id, SEL, id, uint64_t);
typedef void (*MFNativeQQGroupJumpFlagIMP)(id, SEL, id, uint64_t, BOOL);
typedef void (*MFNativeQQGroupJumpBodyIMP)(id, SEL, id, uint64_t, BOOL, id);
typedef void (*MFNativeQQGroupJumpInfoIMP)(id, SEL, id, uint64_t, BOOL, id, id);
typedef void (*MFNativeVoidIMP)(id, SEL);

static MFNativeTwoObjectIMP MFNativeOriginalWeChatJump;
static MFNativeWeChatMessageIMP MFNativeOriginalWeChatMessage;
static MFNativeWeChatReuseMessageIMP MFNativeOriginalWeChatReuseMessage;
static MFNativeWeChatMoveTabIMP MFNativeOriginalWeChatMoveTab;
static MFNativeTwoObjectIMP MFNativeOriginalWeChatDismiss;
static MFNativeTwoObjectIMP MFNativeOriginalWeChatQuickShow;
static MFNativeOneObjectIMP MFNativeOriginalWeChatQuickOpen;

static MFNativeQQCanJumpIMP MFNativeOriginalQQCommonCan;
static MFNativeQQCanJumpIMP MFNativeOriginalQQManagerCan;
static MFNativeQQCanJumpGroupIMP MFNativeOriginalQQCommonCanGroup;
static MFNativeQQCanJumpGroupIMP MFNativeOriginalQQManagerCanGroup;
static MFNativeQQJumpIMP MFNativeOriginalQQCommonJump;
static MFNativeQQJumpIMP MFNativeOriginalQQManagerJump;
static MFNativeQQJumpBodyIMP MFNativeOriginalQQCommonJumpBody;
static MFNativeQQJumpBodyIMP MFNativeOriginalQQManagerJumpBody;
static MFNativeQQJumpInfoIMP MFNativeOriginalQQCommonJumpInfo;
static MFNativeQQJumpInfoIMP MFNativeOriginalQQManagerJumpInfo;
static MFNativeQQGroupJumpIMP MFNativeOriginalQQGroupJump;
static MFNativeQQGroupJumpFlagIMP MFNativeOriginalQQGroupJumpFlag;
static MFNativeQQGroupJumpBodyIMP MFNativeOriginalQQGroupJumpBody;
static MFNativeQQGroupJumpInfoIMP MFNativeOriginalQQGroupJumpInfo;
static MFNativeVoidIMP MFNativeOriginalQQBeginPush;

static void MFNativeWeChatJumpHook(id, SEL, id, id);
static void MFNativeWeChatMessageHook(id, SEL, id, id, BOOL, BOOL, id, id);
static void MFNativeWeChatReuseMessageHook(id, SEL, id, id, BOOL, BOOL,
                                            BOOL, id, id);
static void MFNativeWeChatMoveTabHook(id, SEL, int64_t, BOOL, id);
static void MFNativeWeChatDismissHook(id, SEL, id, id);
static void MFNativeWeChatQuickShowHook(id, SEL, id, id);
static void MFNativeWeChatQuickOpenHook(id, SEL, id);
static BOOL MFNativeQQCanJumpHook(id, SEL, id);
static BOOL MFNativeQQCanJumpGroupHook(id, SEL, id, BOOL);
static void MFNativeQQJumpHook(id, SEL, id, uint64_t);
static void MFNativeQQJumpBodyHook(id, SEL, id, uint64_t, id);
static void MFNativeQQJumpInfoHook(id, SEL, id, uint64_t, id, id);
static void MFNativeQQGroupJumpHook(id, SEL, id, uint64_t);
static void MFNativeQQGroupJumpFlagHook(id, SEL, id, uint64_t, BOOL);
static void MFNativeQQGroupJumpBodyHook(id, SEL, id, uint64_t, BOOL, id);
static void MFNativeQQGroupJumpInfoHook(id, SEL, id, uint64_t, BOOL, id, id);
static void MFNativeQQBeginPushHook(id, SEL);

@interface MFNativeGlobalTransferObserver ()
@property (nonatomic, assign) BOOL started;
@property (nonatomic, copy) NSString *platform;
@property (nonatomic, assign) uint64_t wechatRouteSequence;
@property (nonatomic, assign) uint64_t wechatPendingSequence;
@property (nonatomic, assign) uint64_t wechatBeforeNavigationSequence;
@property (nonatomic, weak, nullable) id wechatExpectedContact;
@property (nonatomic, copy) NSString *wechatPendingRoute;
- (uint64_t)beginWeChatRoute:(NSString *)route
                       first:(nullable id)first
                      second:(nullable id)second;
- (void)noteWeChatTargetContact:(nullable id)contact
                           route:(NSString *)route;
- (void)finishWeChatRoute:(uint64_t)sequence;
- (void)observeQQRoute:(NSString *)route
               identity:(nullable id)identity
             originType:(uint64_t)originType;
- (void)installAttempt:(NSUInteger)attempt;
@end

static const void *MFNativeNormalizedIMP(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static BOOL MFNativeIMPEquals(IMP left, IMP right) {
    return left != NULL && right != NULL &&
        MFNativeNormalizedIMP(left) == MFNativeNormalizedIMP(right);
}

static Method MFNativeDirectMethod(Class owner, SEL selector) {
    unsigned int count = 0;
    Method *methods = owner == Nil ? NULL : class_copyMethodList(owner, &count);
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

static BOOL MFNativeImplementationMatches(IMP implementation,
                                           NSString *image,
                                           uint64_t offset) {
    const void *normalized = implementation == NULL ? NULL :
        MFNativeNormalizedIMP(implementation);
    Dl_info info = {0};
    if (normalized == NULL || dladdr(normalized, &info) == 0 ||
        info.dli_fname == NULL || info.dli_fbase == NULL ||
        (uintptr_t)normalized < (uintptr_t)info.dli_fbase) {
        return NO;
    }
    NSString *actualImage = [[NSString stringWithUTF8String:info.dli_fname]
        lastPathComponent];
    uint64_t actualOffset = (uint64_t)((uintptr_t)normalized -
        (uintptr_t)info.dli_fbase);
    return [actualImage isEqualToString:image] && actualOffset == offset;
}

static BOOL MFNativeInstallExactHook(Class owner,
                                     NSString *selectorName,
                                     const char *types,
                                     NSString *image,
                                     uint64_t offset,
                                     IMP hook,
                                     IMP *original) {
    SEL selector = NSSelectorFromString(selectorName);
    Method method = MFNativeDirectMethod(owner, selector);
    if (method == NULL || method_getTypeEncoding(method) == NULL ||
        strcmp(method_getTypeEncoding(method), types) != 0) {
        return NO;
    }
    if (*original != NULL) {
        return MFNativeImplementationMatches(*original, image, offset) &&
            MFNativeIMPEquals(method_getImplementation(method), hook);
    }
    IMP implementation = method_getImplementation(method);
    if (!MFNativeImplementationMatches(implementation, image, offset)) {
        return NO;
    }
    MSHookMessageEx(owner, selector, hook, original);
    Method installed = MFNativeDirectMethod(owner, selector);
    return *original != NULL &&
        MFNativeImplementationMatches(*original, image, offset) &&
        installed != NULL &&
        MFNativeIMPEquals(method_getImplementation(installed), hook);
}

static UIViewController *MFNativeVisibleController(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            scene.activationState != UISceneActivationStateForegroundActive) {
            continue;
        }
        UIWindow *window = nil;
        for (UIWindow *candidate in ((UIWindowScene *)scene).windows) {
            if (!candidate.hidden && candidate.alpha > 0.01 &&
                candidate.windowLevel == UIWindowLevelNormal &&
                (window == nil || candidate.isKeyWindow)) {
                window = candidate;
            }
        }
        UIViewController *controller = window.rootViewController;
        for (NSUInteger depth = 0; controller != nil && depth < 16;
             depth += 1) {
            UIViewController *next = controller.presentedViewController;
            if (next == nil &&
                [controller isKindOfClass:UINavigationController.class]) {
                next = ((UINavigationController *)controller)
                    .visibleViewController;
            }
            if (next == nil &&
                [controller isKindOfClass:UITabBarController.class]) {
                next = ((UITabBarController *)controller)
                    .selectedViewController;
            }
            if (next == nil || next == controller) {
                return controller;
            }
            controller = next;
        }
    }
    return nil;
}

@implementation MFNativeGlobalTransferObserver

+ (instancetype)sharedObserver {
    static MFNativeGlobalTransferObserver *observer;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ observer = [self new]; });
    return observer;
}

- (void)start {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self start]; });
        return;
    }
    if (self.started) {
        return;
    }
    NSDictionary *info = NSBundle.mainBundle.infoDictionary;
    NSString *bundle = NSBundle.mainBundle.bundleIdentifier ?: @"";
    BOOL wechat = [bundle isEqualToString:MFNativeWeChatBundle] &&
        [info[@"CFBundleShortVersionString"] isEqual:MFNativeWeChatVersion] &&
        [info[@"CFBundleVersion"] isEqual:MFNativeWeChatBuild];
    BOOL qq = [bundle isEqualToString:MFNativeQQBundle] &&
        [info[@"CFBundleShortVersionString"] isEqual:MFNativeQQVersion] &&
        [info[@"CFBundleVersion"] isEqual:MFNativeQQBuild];
    if (!wechat && !qq) {
        return;
    }
    self.platform = wechat ? @"wechat" : @"qq";
    self.started = YES;
    [self installAttempt:0];
    NSLog(@"[MeiFlow] native-global-transfer-observer event=started platform=%@ exactVersion=1 observerOnly=1 nativeBehaviorMutated=0 dockBehaviorMutated=0 identityLogged=0 contentCaptured=0",
          self.platform);
}

- (void)installAttempt:(NSUInteger)attempt {
    if (!self.started || attempt > 8) {
        return;
    }
    BOOL complete = NO;
    if ([self.platform isEqualToString:@"wechat"]) {
        Class manager = NSClassFromString(@"CAppViewControllerManager");
        Class quick = NSClassFromString(
            @"QuickReplyFullscreenAnimateViewController");
        complete =
            MFNativeInstallExactHook(manager, @"jumpToChat:msgToLocate:",
                "v32@0:8@16@24", @"WeChat", 0x139bc4,
                (IMP)MFNativeWeChatJumpHook,
                (IMP *)&MFNativeOriginalWeChatJump) &&
            MFNativeInstallExactHook(manager,
                @"newMessageByContact:msgWrapToAdd:showMainView:animated:extraInfo:completion:",
                "v56@0:8@16@24B32B36@40@?48", @"WeChat", 0x135a30,
                (IMP)MFNativeWeChatMessageHook,
                (IMP *)&MFNativeOriginalWeChatMessage) &&
            MFNativeInstallExactHook(manager,
                @"newMessageByContact:msgWrapToAdd:showMainView:animated:reuse:extraInfo:completion:",
                "v60@0:8@16@24B32B36B40@44@?52", @"WeChat", 0x135a64,
                (IMP)MFNativeWeChatReuseMessageHook,
                (IMP *)&MFNativeOriginalWeChatReuseMessage) &&
            MFNativeInstallExactHook(manager,
                @"moveToTab:showMainView:completion:",
                "v36@0:8q16B24@?28", @"WeChat", 0x135870,
                (IMP)MFNativeWeChatMoveTabHook,
                (IMP *)&MFNativeOriginalWeChatMoveTab) &&
            MFNativeInstallExactHook(manager,
                @"dismissAllPresentedViewController:completion:",
                "v32@0:8@16@?24", @"WeChat", 0x132370,
                (IMP)MFNativeWeChatDismissHook,
                (IMP *)&MFNativeOriginalWeChatDismiss) &&
            MFNativeInstallExactHook(object_getClass(quick),
                @"showFullscreenAnimateWith:openSessionContact:",
                "v32@0:8@16@24", @"WeChat", 0x4bc5314,
                (IMP)MFNativeWeChatQuickShowHook,
                (IMP *)&MFNativeOriginalWeChatQuickShow) &&
            MFNativeInstallExactHook(quick, @"openSessionWithComplete:",
                "v24@0:8@?16", @"WeChat", 0x4bc7018,
                (IMP)MFNativeWeChatQuickOpenHook,
                (IMP *)&MFNativeOriginalWeChatQuickOpen);
    } else {
        Class commonMeta = object_getClass(NSClassFromString(
            @"RemoteNotificationCommonUtil"));
        Class managerMeta = object_getClass(NSClassFromString(
            @"RemoteNotificationJumpManager"));
        complete =
            MFNativeInstallExactHook(commonMeta, @"canJumpToAIOWithUin:",
                "B24@0:8@16", @"QQ", 0xd842550,
                (IMP)MFNativeQQCanJumpHook,
                (IMP *)&MFNativeOriginalQQCommonCan) &&
            MFNativeInstallExactHook(managerMeta, @"canJumpToAIOWithUin:",
                "B24@0:8@16", @"QQ", 0xd8434c0,
                (IMP)MFNativeQQCanJumpHook,
                (IMP *)&MFNativeOriginalQQManagerCan) &&
            MFNativeInstallExactHook(commonMeta,
                @"canJumpToAIOWithUin:jumpGroupGuild:",
                "B28@0:8@16B24", @"QQ", 0xd842558,
                (IMP)MFNativeQQCanJumpGroupHook,
                (IMP *)&MFNativeOriginalQQCommonCanGroup) &&
            MFNativeInstallExactHook(managerMeta,
                @"canJumpToAIOWithUin:jumpGroupGuild:",
                "B28@0:8@16B24", @"QQ", 0xd8434c8,
                (IMP)MFNativeQQCanJumpGroupHook,
                (IMP *)&MFNativeOriginalQQManagerCanGroup) &&
            MFNativeInstallExactHook(commonMeta, @"jumpToAIOVC:originType:",
                "v32@0:8@16Q24", @"QQ", 0xd842870,
                (IMP)MFNativeQQJumpHook,
                (IMP *)&MFNativeOriginalQQCommonJump) &&
            MFNativeInstallExactHook(managerMeta, @"jumpToAIOVC:originType:",
                "v32@0:8@16Q24", @"QQ", 0xd843b90,
                (IMP)MFNativeQQJumpHook,
                (IMP *)&MFNativeOriginalQQManagerJump) &&
            MFNativeInstallExactHook(commonMeta,
                @"jumpToAIOVC:originType:bodyContent:",
                "v40@0:8@16Q24@32", @"QQ", 0xd842878,
                (IMP)MFNativeQQJumpBodyHook,
                (IMP *)&MFNativeOriginalQQCommonJumpBody) &&
            MFNativeInstallExactHook(managerMeta,
                @"jumpToAIOVC:originType:bodyContent:",
                "v40@0:8@16Q24@32", @"QQ", 0xd8437a8,
                (IMP)MFNativeQQJumpBodyHook,
                (IMP *)&MFNativeOriginalQQManagerJumpBody) &&
            MFNativeInstallExactHook(commonMeta,
                @"jumpToAIOVC:originType:bodyContent:userInfo:",
                "v48@0:8@16Q24@32@40", @"QQ", 0xd842880,
                (IMP)MFNativeQQJumpInfoHook,
                (IMP *)&MFNativeOriginalQQCommonJumpInfo) &&
            MFNativeInstallExactHook(managerMeta,
                @"jumpToAIOVC:originType:bodyContent:userInfo:",
                "v48@0:8@16Q24@32@40", @"QQ", 0xd8437b0,
                (IMP)MFNativeQQJumpInfoHook,
                (IMP *)&MFNativeOriginalQQManagerJumpInfo) &&
            MFNativeInstallExactHook(managerMeta,
                @"jumpToGroupAIOVCWithGroupCode:originType:",
                "v32@0:8@16Q24", @"QQ", 0xd84460c,
                (IMP)MFNativeQQGroupJumpHook,
                (IMP *)&MFNativeOriginalQQGroupJump) &&
            MFNativeInstallExactHook(managerMeta,
                @"jumpToGroupAIOVCWithGroupCode:originType:jumpGroupGuild:",
                "v36@0:8@16Q24B32", @"QQ", 0xd844604,
                (IMP)MFNativeQQGroupJumpFlagHook,
                (IMP *)&MFNativeOriginalQQGroupJumpFlag) &&
            MFNativeInstallExactHook(managerMeta,
                @"jumpToGroupAIOVCWithGroupCode:originType:jumpGroupGuild:bodyContent:",
                "v44@0:8@16Q24B32@36", @"QQ", 0xd843ff8,
                (IMP)MFNativeQQGroupJumpBodyHook,
                (IMP *)&MFNativeOriginalQQGroupJumpBody) &&
            MFNativeInstallExactHook(managerMeta,
                @"jumpToGroupAIOVCWithGroupCode:originType:jumpGroupGuild:bodyContent:userInfo:",
                "v52@0:8@16Q24B32@36@44", @"QQ", 0xd844000,
                (IMP)MFNativeQQGroupJumpInfoHook,
                (IMP *)&MFNativeOriginalQQGroupJumpInfo) &&
            MFNativeInstallExactHook(managerMeta,
                @"beginJumpingToAIOFromPush", "v16@0:8", @"QQ",
                0xd8465ec, (IMP)MFNativeQQBeginPushHook,
                (IMP *)&MFNativeOriginalQQBeginPush);
    }
    NSLog(@"[MeiFlow] native-global-transfer-observer event=hook-install platform=%@ attempt=%lu complete=%d observerOnly=1 nativeBehaviorMutated=0 dockBehaviorMutated=0 identityLogged=0 contentCaptured=0",
          self.platform, (unsigned long)attempt, complete);
    if (!complete) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
            (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self installAttempt:attempt + 1];
        });
    }
}

- (uint64_t)beginWeChatRoute:(NSString *)route
                       first:(id)first
                      second:(id)second {
    self.wechatRouteSequence += 1;
    self.wechatPendingSequence = self.wechatRouteSequence;
    self.wechatBeforeNavigationSequence =
        [MFWeChatQuickReplyPassiveNavigationProbe sharedProbe]
            .latestFullNavigationSequence;
    self.wechatExpectedContact = nil;
    self.wechatPendingRoute = route ?: @"unknown";
    UIViewController *visible = MFNativeVisibleController();
    NSLog(@"[MeiFlow] native-global-transfer-observer event=wechat-route-observed route=%@ sequence=%llu firstPresent=%d firstClass=%@ secondPresent=%d secondClass=%@ callbackOnMain=%d visibleBeforeClass=%@ nativeBehaviorMutated=0 dockBehaviorMutated=0 identityLogged=0 contentCaptured=0",
          self.wechatPendingRoute,
          (unsigned long long)self.wechatPendingSequence,
          first != nil,
          first == nil ? @"" : NSStringFromClass([first class]),
          second != nil,
          second == nil ? @"" : NSStringFromClass([second class]),
          NSThread.isMainThread,
          visible == nil ? @"" : NSStringFromClass(visible.class));
    return self.wechatPendingSequence;
}

- (void)noteWeChatTargetContact:(id)contact route:(NSString *)route {
    Class contactClass = NSClassFromString(@"CContact");
    BOOL exact = contact != nil && contactClass != Nil &&
        object_getClass(contact) == contactClass;
    if (exact) {
        self.wechatExpectedContact = contact;
    }
    NSLog(@"[MeiFlow] native-global-transfer-observer event=wechat-target-observed route=%@ targetPresent=%d targetClass=%@ targetExactContact=%d completionCandidate=1 identityLogged=0 contentCaptured=0",
          route ?: @"unknown",
          contact != nil,
          contact == nil ? @"" : NSStringFromClass([contact class]),
          exact);
}

- (void)finishWeChatRoute:(uint64_t)sequence {
    uint64_t before = self.wechatBeforeNavigationSequence;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(0.80 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil ||
            strongSelf.wechatPendingSequence != sequence) {
            return;
        }
        MFWeChatQuickReplyPassiveNavigationProbe *probe =
            [MFWeChatQuickReplyPassiveNavigationProbe sharedProbe];
        uint64_t after = probe.latestFullNavigationSequence;
        id expected = strongSelf.wechatExpectedContact;
        BOOL matched = expected != nil && after > before &&
            [probe isContact:expected
                observedForFullNavigationSequence:after];
        UIViewController *visible = MFNativeVisibleController();
        NSLog(@"[MeiFlow] native-global-transfer-observer event=wechat-route-settled route=%@ sequence=%llu fullNavigationAdvanced=%d targetContactPresent=%d targetObserved=%d visibleAfterClass=%@ observerDelayMilliseconds=800 nativeBehaviorMutated=0 dockBehaviorMutated=0 identityLogged=0 contentCaptured=0",
              strongSelf.wechatPendingRoute ?: @"unknown",
              (unsigned long long)sequence,
              after > before,
              expected != nil,
              matched,
              visible == nil ? @"" : NSStringFromClass(visible.class));
    });
}

- (void)observeQQRoute:(NSString *)route
               identity:(id)identity
             originType:(uint64_t)originType {
    [[MFObservedPlatformQuickReplyProbe sharedProbe]
        observeNativeGlobalTransferRouteKind:route
                               identityValue:identity
                                  originType:originType];
}

@end

static void MFNativeWeChatJumpHook(id receiver, SEL selector,
                                   id first, id second) {
    MFNativeGlobalTransferObserver *observer =
        [MFNativeGlobalTransferObserver sharedObserver];
    uint64_t sequence = [observer beginWeChatRoute:@"jump-to-chat"
                                             first:first second:second];
    MFNativeOriginalWeChatJump(receiver, selector, first, second);
    [observer finishWeChatRoute:sequence];
}

static void MFNativeWeChatMessageHook(id receiver, SEL selector,
        id contact, id message, BOOL showMain, BOOL animated,
        id extra, id completion) {
    MFNativeGlobalTransferObserver *observer =
        [MFNativeGlobalTransferObserver sharedObserver];
    uint64_t sequence = [observer beginWeChatRoute:@"new-message"
                                             first:contact second:message];
    [observer noteWeChatTargetContact:contact route:@"new-message"];
    MFNativeOriginalWeChatMessage(receiver, selector, contact, message,
        showMain, animated, extra, completion);
    [observer finishWeChatRoute:sequence];
}

static void MFNativeWeChatReuseMessageHook(id receiver, SEL selector,
        id contact, id message, BOOL showMain, BOOL animated, BOOL reuse,
        id extra, id completion) {
    MFNativeGlobalTransferObserver *observer =
        [MFNativeGlobalTransferObserver sharedObserver];
    uint64_t sequence = [observer beginWeChatRoute:@"new-message-reuse"
                                             first:contact second:message];
    [observer noteWeChatTargetContact:contact route:@"new-message-reuse"];
    MFNativeOriginalWeChatReuseMessage(receiver, selector, contact, message,
        showMain, animated, reuse, extra, completion);
    [observer finishWeChatRoute:sequence];
}

static void MFNativeWeChatMoveTabHook(id receiver, SEL selector,
                                      int64_t index, BOOL show, id completion) {
    NSLog(@"[MeiFlow] native-global-transfer-observer event=wechat-navigation-step step=move-tab tabIndex=%lld showMain=%d completionPresent=%d observerOnly=1 identityLogged=0 contentCaptured=0",
          (long long)index, show, completion != nil);
    MFNativeOriginalWeChatMoveTab(receiver, selector, index, show, completion);
}

static void MFNativeWeChatDismissHook(id receiver, SEL selector,
                                      id controller, id completion) {
    NSLog(@"[MeiFlow] native-global-transfer-observer event=wechat-navigation-step step=dismiss-presented controllerPresent=%d controllerClass=%@ completionPresent=%d observerOnly=1 identityLogged=0 contentCaptured=0",
          controller != nil,
          controller == nil ? @"" : NSStringFromClass([controller class]),
          completion != nil);
    MFNativeOriginalWeChatDismiss(receiver, selector, controller, completion);
}

static void MFNativeWeChatQuickShowHook(id receiver, SEL selector,
                                        id view, id contact) {
    MFNativeGlobalTransferObserver *observer =
        [MFNativeGlobalTransferObserver sharedObserver];
    uint64_t sequence = [observer beginWeChatRoute:@"quickreply-show"
                                             first:view second:contact];
    [observer noteWeChatTargetContact:contact route:@"quickreply-show"];
    MFNativeOriginalWeChatQuickShow(receiver, selector, view, contact);
    [observer finishWeChatRoute:sequence];
}

static void MFNativeWeChatQuickOpenHook(id receiver, SEL selector,
                                        id completion) {
    uint64_t sequence = [[MFNativeGlobalTransferObserver sharedObserver]
        beginWeChatRoute:@"quickreply-open" first:nil second:completion];
    MFNativeOriginalWeChatQuickOpen(receiver, selector, completion);
    [[MFNativeGlobalTransferObserver sharedObserver]
        finishWeChatRoute:sequence];
}

static BOOL MFNativeQQCanJumpHook(id receiver, SEL selector, id identity) {
    BOOL common = receiver == NSClassFromString(
        @"RemoteNotificationCommonUtil");
    BOOL result = common ?
        MFNativeOriginalQQCommonCan(receiver, selector, identity) :
        MFNativeOriginalQQManagerCan(receiver, selector, identity);
    NSLog(@"[MeiFlow] native-global-transfer-observer event=qq-can-jump owner=%@ argumentPresent=%d argumentClass=%@ accepted=%d identityLogged=0 contentCaptured=0",
          common ? @"common" : @"manager", identity != nil,
          identity == nil ? @"" : NSStringFromClass([identity class]), result);
    return result;
}

static BOOL MFNativeQQCanJumpGroupHook(id receiver, SEL selector,
                                       id identity, BOOL groupGuild) {
    BOOL common = receiver == NSClassFromString(
        @"RemoteNotificationCommonUtil");
    BOOL result = common ?
        MFNativeOriginalQQCommonCanGroup(receiver, selector, identity,
                                         groupGuild) :
        MFNativeOriginalQQManagerCanGroup(receiver, selector, identity,
                                          groupGuild);
    NSLog(@"[MeiFlow] native-global-transfer-observer event=qq-can-jump owner=%@ argumentPresent=%d argumentClass=%@ groupGuild=%d accepted=%d identityLogged=0 contentCaptured=0",
          common ? @"common" : @"manager", identity != nil,
          identity == nil ? @"" : NSStringFromClass([identity class]),
          groupGuild, result);
    return result;
}

static void MFNativeQQJumpHook(id receiver, SEL selector,
                               id identity, uint64_t originType) {
    BOOL common = receiver == NSClassFromString(
        @"RemoteNotificationCommonUtil");
    [[MFNativeGlobalTransferObserver sharedObserver]
        observeQQRoute:common ? @"common-c2c" : @"manager-c2c"
                 identity:identity originType:originType];
    (common ? MFNativeOriginalQQCommonJump : MFNativeOriginalQQManagerJump)(
        receiver, selector, identity, originType);
}

static void MFNativeQQJumpBodyHook(id receiver, SEL selector,
        id identity, uint64_t originType, id body) {
    BOOL common = receiver == NSClassFromString(
        @"RemoteNotificationCommonUtil");
    [[MFNativeGlobalTransferObserver sharedObserver]
        observeQQRoute:common ? @"common-c2c-body" : @"manager-c2c-body"
                 identity:identity originType:originType];
    (common ? MFNativeOriginalQQCommonJumpBody :
              MFNativeOriginalQQManagerJumpBody)(
        receiver, selector, identity, originType, body);
}

static void MFNativeQQJumpInfoHook(id receiver, SEL selector,
        id identity, uint64_t originType, id body, id info) {
    BOOL common = receiver == NSClassFromString(
        @"RemoteNotificationCommonUtil");
    [[MFNativeGlobalTransferObserver sharedObserver]
        observeQQRoute:common ? @"common-c2c-info" : @"manager-c2c-info"
                 identity:identity originType:originType];
    (common ? MFNativeOriginalQQCommonJumpInfo :
              MFNativeOriginalQQManagerJumpInfo)(
        receiver, selector, identity, originType, body, info);
}

static void MFNativeQQGroupJumpHook(id receiver, SEL selector,
                                    id identity, uint64_t originType) {
    [[MFNativeGlobalTransferObserver sharedObserver]
        observeQQRoute:@"manager-group" identity:identity
             originType:originType];
    MFNativeOriginalQQGroupJump(receiver, selector, identity, originType);
}

static void MFNativeQQGroupJumpFlagHook(id receiver, SEL selector,
        id identity, uint64_t originType, BOOL groupGuild) {
    [[MFNativeGlobalTransferObserver sharedObserver]
        observeQQRoute:groupGuild ? @"manager-group-guild" : @"manager-group"
                 identity:identity originType:originType];
    MFNativeOriginalQQGroupJumpFlag(receiver, selector, identity,
                                    originType, groupGuild);
}

static void MFNativeQQGroupJumpBodyHook(id receiver, SEL selector,
        id identity, uint64_t originType, BOOL groupGuild, id body) {
    [[MFNativeGlobalTransferObserver sharedObserver]
        observeQQRoute:groupGuild ? @"manager-group-guild-body" :
                                   @"manager-group-body"
                 identity:identity originType:originType];
    MFNativeOriginalQQGroupJumpBody(receiver, selector, identity,
        originType, groupGuild, body);
}

static void MFNativeQQGroupJumpInfoHook(id receiver, SEL selector,
        id identity, uint64_t originType, BOOL groupGuild, id body, id info) {
    [[MFNativeGlobalTransferObserver sharedObserver]
        observeQQRoute:groupGuild ? @"manager-group-guild-info" :
                                   @"manager-group-info"
                 identity:identity originType:originType];
    MFNativeOriginalQQGroupJumpInfo(receiver, selector, identity,
        originType, groupGuild, body, info);
}

static void MFNativeQQBeginPushHook(id receiver, SEL selector) {
    NSLog(@"[MeiFlow] native-global-transfer-observer event=qq-push-transaction stage=begin callbackOnMain=%d observerOnly=1 identityLogged=0 contentCaptured=0",
          NSThread.isMainThread);
    MFNativeOriginalQQBeginPush(receiver, selector);
}
