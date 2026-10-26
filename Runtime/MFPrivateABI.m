#import "MFPrivateABI.h"
#import "MFVerboseLogging.h"

#import <objc/runtime.h>
#include <string.h>

// The process-wide record of hook installations (audit D17). Every
// MFPrivateABIInstallHook call lands here; the verbose presentation ABI
// snapshot writes the table out.
static NSMutableArray<NSDictionary<NSString *, id> *> *MFPrivateABIHookTable;
static NSLock *MFPrivateABIHookTableLock;

// ---------- the hook contract table (audit D17 / R2) ----------
// One row per hook an owner installs. Shapes are what the owner's own check
// accepts; a row without shapes is an owner that validates by image, offset or
// capability registry (recorded as "unchecked").
static const MFPrivateABIHookContract MFPrivateABIHookContractTable[] = {
    {"camera-daemon", "FigCaptureClientSessionMonitorClient", "hasBackgroundCameraAccess", "B@:|c@:", "mediaserverd", "a MeiFlow small-window client keeps background camera access"},
    {"camera-daemon", "FigCaptureClientApplicationStateMonitorClient", "hasBackgroundCameraAccess", "B@:|c@:", "mediaserverd", "a MeiFlow small-window client keeps background camera access"},
    {"external-application-router", "SBMainWorkspace", "_handleOpenApplicationRequest:options:activationSettings:origin:withResult:", "v@:@@@@@?", "SpringBoard", "diagnostic scope around a Workspace open request"},
    {"external-application-router", "SBMainWorkspace", "_handleTrustedOpenRequestForApplication:options:activationSettings:origin:withResult:", "v@:@@@@@?", "SpringBoard", "diagnostic scope around a trusted open request"},
    {"external-application-router", "SBMainWorkspace", "_handleUntrustedOpenRequestForApplication:options:activationSettings:origin:withResult:", "v@:@@@@@?", "SpringBoard", "diagnostic scope around an untrusted open request"},
    {"external-application-router", "SBMainWorkspace", "_handleUserActionRequest:options:activationSettings:origin:withResult:", "v@:@@@@@?", "SpringBoard", "user-action open: activation settings scoped by the native router"},
    {"external-application-router", "SpringBoard", "_openURLCore:display:animating:activationSettings:origin:withResult:", "v@:@@B@@@|v@:@@c@@@", "SpringBoard", "diagnostic scope around a URL open"},
    {"external-application-router", "SBWorkspaceApplicationSceneTransitionContext", "setBackground:", "v@:B|v@:c", "SpringBoard", "transition context field logged for the external route"},
    {"external-application-router", "SBWorkspaceApplicationSceneTransitionContext", "setAnimationDisabled:", "v@:B|v@:c", "SpringBoard", "transition context field logged for the external route"},
    {"external-application-router", "SBMainWorkspace", "_executeApplicationTransitionRequest:", "B@:@|c@:@", "SpringBoard", "the native router may intercept an application transition"},
    {"external-application-router", "SBWorkspaceApplicationSceneTransitionContext", "sendActivationResultError:", "v@:@", "SpringBoard", "the native router observes the activation result"},
    {"workspace-route-observer", "SBMainWorkspace", "_handleOpenApplicationRequest:options:activationSettings:origin:withResult:", "v@:@@@@@?", "SpringBoard", "observer only: will-handle / returned of a Workspace open route"},
    {"workspace-route-observer", "SBMainWorkspace", "_handleTrustedOpenRequestForApplication:options:activationSettings:origin:withResult:", "v@:@@@@@?", "SpringBoard", "observer only: will-handle / returned of a trusted open route"},
    {"workspace-route-observer", "SBMainWorkspace", "_handleUntrustedOpenRequestForApplication:options:activationSettings:origin:withResult:", "v@:@@@@@?", "SpringBoard", "observer only: will-handle / returned of an untrusted open route"},
    {"scene-orientation-system-observer", "SBTraitsSceneParticipantDelegate", "scene:didUpdateClientSettingsWithDiff:oldClientSettings:transitionContext:", "*@:@@@@", "SpringBoard", "observer only: a scene's orientation client settings changed"},
    {"scene-orientation-system-observer", "SBTraitsSceneParticipantDelegate", "actuateOrientationSettingsWithContext:", "*@:@", "SpringBoard", "observer only: orientation settings actuated"},
    {"scene-orientation-system-observer", "SBTraitsSceneOrientationRequestAssistant", "_startSceneOrientationRequestWithDesiredOrientations:error:", "*@:Q^@", "SpringBoard", "observer only: an orientation request started"},
    {"scene-task-lifecycle-bridge", "SBSceneLayoutWorkspaceTransaction", "_prepareScenesForTransition", "v@:", "SpringBoard", "task bridge: scenes prepared for a layout transition"},
    {"scene-task-lifecycle-bridge", "SBSceneLayoutWorkspaceTransaction", "_updateScenesForTransitionCompletion", "v@:", "SpringBoard", "task bridge: scenes updated after a layout transition"},
    {"scene-task-lifecycle-bridge", "UIApplicationSceneDeactivationManager", "_setDeactivationReasons:onScene:withSettings:reason:", "v@:Q@@@|v@:q@@@|v@:L@@@|v@:l@@@", "UIKitCore", "task bridge: deactivation reasons applied to a scene"},
    {"scene-task-lifecycle-bridge", "SpringBoard", "frontDisplayDidChange:", "v@:@", "SpringBoard", "observer only: the front display changed"},
    {"scene-task-lifecycle-bridge", "SBDeviceApplicationSceneHandle", "_didDestroyScene:", "v@:@", "SpringBoard", "observer only: a scene was destroyed"},
    {"scene-task-lifecycle-bridge", "SBTransitionSwitcherModifierEvent", "description", "@@:", "SpringBoard", "exact-description quarantine hook for the switcher transition event"},
    {"scene-owner-handoff-controller", "", "_setActivePrioritizedPresenter:", "v@:@", "SpringBoard", "display-ownership hand-off: the presenter setter on the resolved owner class"},
    {"home-gesture-continuation", "SBHomeGestureSwitcherModifier", "_updateForGestureDidEndWithEvent:", "@@:@", "SpringBoard", "home gesture continuation: the end-of-gesture event"},
    {"home-gesture-continuation", "SBHomeGestureFinalDestinationSwitcherModifier", "currentFinalDestination", "Q@:|q@:", "SpringBoard", "home gesture continuation: the final destination"},
    {"home-gesture-continuation", "SBHomeGestureSwitcherModifier", "_hasPausedEnoughForFlyIn", "B@:", "SpringBoard", "home gesture continuation: the fly-in pause"},
    {"home-gesture-continuation", "SBHomeGestureSwitcherModifier", "_inMultitaskingForLocation:translation:", "B@:{CGPoint=dd}{CGPoint=dd}", "SpringBoard", "home gesture continuation: the multitasking threshold"},
    {"platform-quick-reply-hook-coordinator", "UIViewController", "viewWillAppear:", "v@:B", "UIKitCore", "QQ / Douyin: a controller is about to appear"},
    {"platform-quick-reply-hook-coordinator", "UIViewController", "viewDidAppear:", "v@:B", "UIKitCore", "QQ / Douyin: a controller appeared"},
    {"platform-quick-reply-hook-coordinator", "_TtC9ProAvatar13ProAvatarView", "msgListCellSetDataWithPeerUin:chatType:", "v@:@i", "QQ", "QQ avatar view bound to a list cell (capability registry)"},
    {"platform-quick-reply-hook-coordinator", "_TtC9ProAvatar13ProAvatarView", "loadAvatarWithIdentity:type:sceneId:size:shape:param:", "v@:@qqqq@", "QQ", "QQ avatar load (capability registry)"},
    {"platform-quick-reply-hook-coordinator", "", "collectionView:didSelectItemAtIndexPath:", "v@:@@", "QQ", "QQ recent list selection on the resolved delegate owner"},
    {"platform-quick-reply-hook-coordinator", "GroupRemoteNotificationHandler", "openAIOWithIsInGroupAssistant:groupCode:type:jumpGroupGuild:bodyContent:userInfo:", "v@:B@QB@@", "QQ", "QQ group remote notification open (class method)"},
    {"platform-quick-reply-hook-coordinator", "AWEIMChatListViewController", "adapter_tableView:didSelectRowAtIndexPath:isFromAvatar:", "v@:@@B", "AwemeCore", "Douyin list selection"},
    {"platform-quick-reply-hook-coordinator", "AWEIMChatListViewController", "setChatList:", "v@:@", "AwemeCore", "Douyin list update"},
    {"platform-quick-reply-hook-coordinator", "IESIMChatDataManager", "p_notifyChatsUpdated:", "v@:@", "AwemeCore", "Douyin chats updated (legacy)"},
    {"platform-quick-reply-hook-coordinator", "IESIMChatDataManager", "p_notifyChatsUpdated_new:", "v@:@", "AwemeCore", "Douyin chats updated"},
    {"platform-quick-reply-hook-coordinator", "IESIMChatDataManager", "conversationDataSource:didLoadAllConversations:", "v@:@@", "AwemeCore", "Douyin full inventory loaded"},
    {"qq-remote-notification-route", "RemoteNotificationCommonUtil", "jumpToAIOVC:originType:", "v@:@Q", "QQ", "QQ remote notification route (basic, production)"},
    {"qq-remote-notification-route", "RemoteNotificationCommonUtil", "jumpToAIOVC:originType:bodyContent:", "v@:@Q@", "QQ", "QQ remote notification route (body, evidence only)"},
    {"qq-remote-notification-route", "RemoteNotificationCommonUtil", "jumpToAIOVC:originType:bodyContent:userInfo:", "v@:@Q@@", "QQ", "QQ remote notification route (full, evidence only)"},
    {"qq-notification-service-identity", "NotificationService", "didReceiveNotificationRequest:withContentHandler:", "v@:@@?", "QQNotificationService", "QQ notification extension: identity envelope"},
    {"wechat-notification-service-identity", "ChatMessageIntentHandler", "handleNotificationContent:userInfo:contentHandler:", "v@:@@@?", "WeChatNotificationServiceExtension", "WeChat notification extension: identity envelope (class method)"},
    {"wechat-quick-reply-entry", "UIViewController", "viewDidAppear:", "v@:B", "UIKitCore", "WeChat: a controller appeared"},
    {"wechat-local-notification-identity-producer", "UNUserNotificationCenter", "addNotificationRequest:withCompletionHandler:", "v@:@@?", "UserNotifications", "WeChat local notification: identity envelope attached"},
    {"wechat-unread-events", "", "p_notifyNewMsg:withNotifyFlag:", "v@:@q", "WeChat", "WeChat unread: a new message notified (resolved owner class)"},
    {"wechat-unread-events", "", "OnUnReadCountChange:", "v@:@", "WeChat", "WeChat unread: the unread count changed (resolved owner class)"},
};

NSString *MFPrivateABITypeShape(const char *types) {
    if (types == NULL) {
        return @"";
    }
    NSMutableString *shape = [NSMutableString string];
    for (const char *c = types; *c != '\0'; c += 1) {
        if (*c >= '0' && *c <= '9') {
            continue;
        }
        [shape appendFormat:@"%c", *c];
    }
    return [shape copy];
}

static const MFPrivateABIHookContract *MFPrivateABIHookContractLookup(NSString *owner, Class cls, SEL selector) {
    const char *ownerName = owner.UTF8String;
    const char *className = cls == Nil ? "" : class_getName(cls);
    const char *selectorName = selector == NULL ? "" : sel_getName(selector);
    if (ownerName == NULL) {
        return NULL;
    }
    const MFPrivateABIHookContract *fallback = NULL;
    for (size_t i = 0; i < sizeof(MFPrivateABIHookContractTable) / sizeof(MFPrivateABIHookContractTable[0]); i += 1) {
        const MFPrivateABIHookContract *row = &MFPrivateABIHookContractTable[i];
        if (strcmp(row->owner, ownerName) != 0 || strcmp(row->selector, selectorName) != 0) {
            continue;
        }
        if (row->className[0] == '\0' || strcmp(row->className, className) == 0) {
            return row;
        }
        if (fallback == NULL) {
            fallback = row;
        }
    }
    return fallback;
}

// matched / mismatch / unlisted / unchecked
static NSString *MFPrivateABIHookContractVerdict(const MFPrivateABIHookContract *row, NSString *shape) {
    if (row == NULL) {
        return @"unlisted";
    }
    if (row->shapes[0] == '\0') {
        return @"unchecked";
    }
    for (NSString *expected in [[NSString stringWithUTF8String:row->shapes] componentsSeparatedByString:@"|"]) {
        if ([expected hasPrefix:@"*"]) {
            if (shape.length > 0 && [[shape substringFromIndex:1] isEqualToString:[expected substringFromIndex:1]]) {
                return @"matched";
            }
        } else if ([expected isEqualToString:shape]) {
            return @"matched";
        }
    }
    return @"mismatch";
}

NSArray<NSDictionary<NSString *, id> *> *MFPrivateABIHookContracts(void) {
    NSMutableArray *rows = [NSMutableArray array];
    for (size_t i = 0; i < sizeof(MFPrivateABIHookContractTable) / sizeof(MFPrivateABIHookContractTable[0]); i += 1) {
        const MFPrivateABIHookContract *row = &MFPrivateABIHookContractTable[i];
        [rows addObject:@{
            @"owner": [NSString stringWithUTF8String:row->owner],
            @"class": [NSString stringWithUTF8String:row->className],
            @"selector": [NSString stringWithUTF8String:row->selector],
            @"shapes": [NSString stringWithUTF8String:row->shapes],
            @"image": [NSString stringWithUTF8String:row->image],
            @"purpose": [NSString stringWithUTF8String:row->purpose]
        }];
    }
    return [rows copy];
}

void MFPrivateABIRecordHookInstallation(NSString *owner, Class cls, SEL selector, BOOL originalCaptured) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        MFPrivateABIHookTable = [NSMutableArray array];
        MFPrivateABIHookTableLock = [NSLock new];
    });
    Method method = cls == Nil || selector == NULL ? NULL : class_getInstanceMethod(cls, selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    // The contract table (audit D17 / R2): the shape the owner accepts versus
    // the method's; recorded, never enforced here.
    NSString *shape = MFPrivateABITypeShape(types);
    const MFPrivateABIHookContract *contract = MFPrivateABIHookContractLookup(owner, cls, selector);
    NSString *verdict = MFPrivateABIHookContractVerdict(contract, shape);
    NSDictionary<NSString *, id> *record = @{
        @"owner": owner ?: @"",
        @"class": cls == Nil ? @"" : NSStringFromClass(cls),
        @"selector": selector == NULL ? @"" : NSStringFromSelector(selector),
        @"types": types == NULL ? @"" : [NSString stringWithUTF8String:types],
        @"shape": shape,
        @"contract": verdict,
        @"expectedShapes": contract == NULL ? @"" : [NSString stringWithUTF8String:contract->shapes],
        @"purpose": contract == NULL ? @"" : [NSString stringWithUTF8String:contract->purpose],
        @"originalCaptured": @(originalCaptured),
        @"at": @(NSDate.date.timeIntervalSince1970)
    };
    [MFPrivateABIHookTableLock lock];
    if (MFPrivateABIHookTable.count < 256) {
        [MFPrivateABIHookTable addObject:record];
    }
    [MFPrivateABIHookTableLock unlock];
    MFVerboseLog(@"[MeiFlow] private-abi event=hook-installed owner=%@ class=%@ selector=%@ originalCaptured=%d contract=%@ shape=%@",
                 record[@"owner"], record[@"class"], record[@"selector"], originalCaptured, verdict, shape);
}

NSArray<NSDictionary<NSString *, id> *> *MFPrivateABIInstalledHooks(void) {
    [MFPrivateABIHookTableLock lock];
    NSArray *copy = [MFPrivateABIHookTable copy] ?: @[];
    [MFPrivateABIHookTableLock unlock];
    return copy;
}
