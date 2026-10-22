#import "MFPlatformQuickReplyHookCoordinator.h"
#import "../../Runtime/MFVerboseLogging.h"
#import "../../Runtime/MFPrivateABI.h"
#import "MFPlatformObservedABIConstants.h"
#import "MFPlatformNativeAccess.h"
#import "MFQQDisplayCapabilityRegistry+Private.h"

#import <objc/message.h>
#import <objc/runtime.h>
#include <string.h>

#if __has_include(<substrate.h>)
#import <substrate.h>
#else
#endif

typedef void (*MFObservedViewDidAppearIMP)(id, SEL, BOOL);
typedef void (*MFObservedQQCollectionSelectIMP)(id, SEL, id, id);
typedef void (*MFObservedQQAvatarListBindIMP)(id, SEL, id, int);
typedef void (*MFObservedQQAvatarLoadIMP)(id, SEL, id, int64_t, int64_t,
                                          int64_t, int64_t, id);
typedef void (*MFObservedDouyinSelectIMP)(id, SEL, id, id, BOOL);
typedef void (*MFObservedObjectEventIMP)(id, SEL, id);
typedef void (*MFObservedTwoObjectEventIMP)(id, SEL, id, id);
typedef void (*MFQQGroupRemoteNotificationOpenIMP)(
    Class, SEL, BOOL, id, uint64_t, BOOL, id, id);
typedef void (^MFObservedAvatarCaptureHandler)(UIImage *image);

MFObservedViewDidAppearIMP MFObservedOriginalViewWillAppear;
MFObservedViewDidAppearIMP MFObservedOriginalViewDidAppear;
MFObservedQQCollectionSelectIMP MFObservedOriginalQQCollectionSelect;
MFObservedQQAvatarListBindIMP MFObservedOriginalQQAvatarListBind;
MFObservedQQAvatarLoadIMP MFObservedOriginalQQAvatarLoad;
IMP MFObservedQQAvatarGetImageImplementation;
MFObservedDouyinSelectIMP MFObservedOriginalDouyinSelect;
MFObservedObjectEventIMP MFObservedOriginalDouyinListSetChatList;
MFObservedObjectEventIMP MFObservedOriginalDouyinChatsUpdatedLegacy;
MFObservedObjectEventIMP MFObservedOriginalDouyinChatsUpdated;
MFObservedTwoObjectEventIMP MFObservedOriginalDouyinDidLoadAll;
MFQQGroupRemoteNotificationOpenIMP
    MFObservedOriginalQQGroupRemoteNotificationOpen;
BOOL MFObservedQQCollectionSelectAdmission;
BOOL MFObservedQQAvatarListBindAdmission;
BOOL MFObservedQQAvatarLoadAdmission;
BOOL MFObservedQQAvatarGetImageAdmission;
BOOL MFObservedDouyinSelectAdmission;
BOOL MFObservedDouyinListUpdateAdmission;
BOOL MFObservedDouyinChatsUpdatedLegacyAdmission;
BOOL MFObservedDouyinChatsUpdatedAdmission;
BOOL MFObservedDouyinDidLoadAllAdmission;
BOOL MFObservedQQGroupRemoteNotificationOpenAdmission;
BOOL MFObservedQQGroupRemoteNotificationInstallLogged;

const void *MFObservedAvatarCaptureHandlerKey =
    &MFObservedAvatarCaptureHandlerKey;
const void *MFObservedQQAvatarBindingContextKey =
    &MFObservedQQAvatarBindingContextKey;
const void *MFObservedQQAvatarProductionLoadKey =
    &MFObservedQQAvatarProductionLoadKey;
const void *MFObservedQQAvatarNaturalBindingKey =
    &MFObservedQQAvatarNaturalBindingKey;
const void *MFObservedQQAvatarSpikeNaturalBindingKey =
    &MFObservedQQAvatarSpikeNaturalBindingKey;
const void *MFObservedQQAvatarControlledSpikeKey =
    &MFObservedQQAvatarControlledSpikeKey;

@interface MFPlatformQuickReplyHookCoordinator ()
@property (nonatomic, assign, readwrite) MFQuickReplyPlatform platform;
@property (nonatomic, copy, nullable, readwrite) NSString *processGeneration;
@property (nonatomic, assign, readwrite) uint64_t hookGeneration;
@property (nonatomic, assign, readwrite, getter=isStarted) BOOL started;
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, weak) id<MFPlatformQuickReplyHookCoordinatorSink> sink;
@property (nonatomic, assign) NSUInteger retryAttempt;
@property (nonatomic, assign) BOOL retryScheduled;
@property (nonatomic, assign) BOOL qqGroupNotificationInstallLogged;
@end

Class MFObservedDouyinAvatarCaptureViewClass(void) {
    return [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
        douyinAvatarCaptureViewClass];
}

void MFObservedCancelDouyinAvatarCaptureView(UIImageView *view) {
    [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
        cancelDouyinAvatarCaptureView:view];
}

static MFPlatformQuickReplyHookCoordinator *MFObservedHookCoordinator(void) {
    return [MFPlatformQuickReplyHookCoordinator sharedCoordinator];
}

static void MFObservedAvatarCaptureSetImage(id view, SEL selector,
                                            UIImage *image) {
    struct objc_super superInfo = {
        .receiver = view,
        .super_class = class_getSuperclass(object_getClass(view))
    };
    ((void (*)(struct objc_super *, SEL, id))(void *)objc_msgSendSuper)(
        &superInfo, selector, image);
    MFObservedAvatarCaptureHandler handler = objc_getAssociatedObject(
        view, MFObservedAvatarCaptureHandlerKey);
    if (handler != nil && [image isKindOfClass:UIImage.class] &&
        image.CGImage != NULL) {
        handler(image);
    }
}

static void MFObservedViewWillAppearHook(UIViewController *controller,
                                         SEL selector, BOOL animated) {
    if (MFObservedOriginalViewWillAppear != NULL) {
        MFObservedOriginalViewWillAppear(controller, selector, animated);
    }
    MFPlatformQuickReplyHookCoordinator *coordinator =
        MFObservedHookCoordinator();
    id<MFPlatformQuickReplyHookCoordinatorSink> sink = coordinator.sink;
    if (coordinator.started && sink != nil &&
        [sink respondsToSelector:@selector(hookCoordinator:didObserveViewControllerWillAppear:animated:)]) {
        [sink hookCoordinator:coordinator
            didObserveViewControllerWillAppear:controller animated:animated];
    }
}

static void MFObservedViewDidAppearHook(UIViewController *controller,
                                        SEL selector, BOOL animated) {
    if (MFObservedOriginalViewDidAppear != NULL) {
        MFObservedOriginalViewDidAppear(controller, selector, animated);
    }
    MFPlatformQuickReplyHookCoordinator *coordinator =
        MFObservedHookCoordinator();
    id<MFPlatformQuickReplyHookCoordinatorSink> sink = coordinator.sink;
    if (coordinator.started && sink != nil &&
        [sink respondsToSelector:@selector(hookCoordinator:didObserveViewControllerDidAppear:animated:)]) {
        [sink hookCoordinator:coordinator
            didObserveViewControllerDidAppear:controller animated:animated];
    }
}

static void MFObservedQQCollectionSelectHook(id delegate, SEL selector,
                                              id collectionView, id indexPath) {
    MFPlatformQuickReplyHookCoordinator *coordinator =
        MFObservedHookCoordinator();
    id<MFPlatformQuickReplyHookCoordinatorSink> sink = coordinator.sink;
    if (coordinator.started && MFObservedQQCollectionSelectAdmission &&
        [collectionView isKindOfClass:UICollectionView.class] &&
        [indexPath isKindOfClass:NSIndexPath.class] && sink != nil &&
        [sink respondsToSelector:@selector(hookCoordinator:willObserveQQCollectionSelection:indexPath:)]) {
        [sink hookCoordinator:coordinator
            willObserveQQCollectionSelection:collectionView indexPath:indexPath];
    }
    if (MFObservedOriginalQQCollectionSelect != NULL) {
        MFObservedOriginalQQCollectionSelect(delegate, selector,
                                              collectionView, indexPath);
    }
}

static void MFObservedQQAvatarListBindHook(id view, SEL selector,
                                           id peerUIN, int chatType) {
    MFPlatformQuickReplyHookCoordinator *coordinator =
        MFObservedHookCoordinator();
    id<MFPlatformQuickReplyHookCoordinatorSink> sink = coordinator.sink;
    BOOL admitted = coordinator.started && MFObservedQQAvatarListBindAdmission;
    if (admitted && sink != nil &&
        [sink respondsToSelector:@selector(hookCoordinator:willObserveQQAvatarListBindForView:peerUIN:chatType:)]) {
        [sink hookCoordinator:coordinator
            willObserveQQAvatarListBindForView:view
            peerUIN:peerUIN chatType:chatType];
    }
    if (MFObservedOriginalQQAvatarListBind != NULL) {
        MFObservedOriginalQQAvatarListBind(view, selector, peerUIN, chatType);
    }
    if (admitted && sink != nil &&
        [sink respondsToSelector:@selector(hookCoordinator:didObserveQQAvatarListBindForView:shownImageAvailable:)]) {
        [sink hookCoordinator:coordinator
            didObserveQQAvatarListBindForView:view
            shownImageAvailable:[coordinator shownImageForQQAvatarView:view] != nil];
    }
}

static void MFObservedQQAvatarLoadHook(id view, SEL selector, id identity,
                                       int64_t type, int64_t sceneID,
                                       int64_t size, int64_t shape,
                                       id parameter) {
    MFPlatformQuickReplyHookCoordinator *coordinator =
        MFObservedHookCoordinator();
    id<MFPlatformQuickReplyHookCoordinatorSink> sink = coordinator.sink;
    BOOL admitted = coordinator.started && MFObservedQQAvatarLoadAdmission;
    if (admitted && sink != nil &&
        [sink respondsToSelector:@selector(hookCoordinator:willObserveQQAvatarLoadForView:identity:type:sceneID:size:shape:parameter:)]) {
        [sink hookCoordinator:coordinator
            willObserveQQAvatarLoadForView:view identity:identity type:type
            sceneID:sceneID size:size shape:shape parameter:parameter];
    }
    if (MFObservedOriginalQQAvatarLoad != NULL) {
        MFObservedOriginalQQAvatarLoad(view, selector, identity, type,
                                       sceneID, size, shape, parameter);
    }
    if (admitted && sink != nil &&
        [sink respondsToSelector:@selector(hookCoordinator:didObserveQQAvatarLoadForView:shownImageAvailable:)]) {
        [sink hookCoordinator:coordinator
            didObserveQQAvatarLoadForView:view
            shownImageAvailable:[coordinator shownImageForQQAvatarView:view] != nil];
    }
}

static void MFObservedDouyinSelectHook(id controller, SEL selector,
                                       id tableView, id indexPath,
                                       BOOL fromAvatar) {
    MFPlatformQuickReplyHookCoordinator *coordinator =
        MFObservedHookCoordinator();
    id<MFPlatformQuickReplyHookCoordinatorSink> sink = coordinator.sink;
    if (coordinator.started && MFObservedDouyinSelectAdmission &&
        [tableView isKindOfClass:UITableView.class] &&
        [indexPath isKindOfClass:NSIndexPath.class] && sink != nil &&
        [sink respondsToSelector:@selector(hookCoordinator:willObserveDouyinSelectionWithController:tableView:indexPath:fromAvatar:)]) {
        [sink hookCoordinator:coordinator
            willObserveDouyinSelectionWithController:controller
            tableView:tableView indexPath:indexPath fromAvatar:fromAvatar];
    }
    if (MFObservedOriginalDouyinSelect != NULL) {
        MFObservedOriginalDouyinSelect(controller, selector, tableView,
                                       indexPath, fromAvatar);
    }
}

static void MFObservedDouyinListSetChatListHook(id controller, SEL selector,
                                                id chatList) {
    if (MFObservedOriginalDouyinListSetChatList != NULL) {
        MFObservedOriginalDouyinListSetChatList(controller, selector, chatList);
    }
    MFPlatformQuickReplyHookCoordinator *coordinator =
        MFObservedHookCoordinator();
    id<MFPlatformQuickReplyHookCoordinatorSink> sink = coordinator.sink;
    if (coordinator.started && MFObservedDouyinListUpdateAdmission && sink != nil &&
        [sink respondsToSelector:@selector(hookCoordinator:didObserveDouyinListDidUpdate:)]) {
        [sink hookCoordinator:coordinator didObserveDouyinListDidUpdate:controller];
    }
}

static void MFObservedDouyinChatsUpdatedHook(id manager, SEL selector, id chats) {
    if (MFObservedOriginalDouyinChatsUpdated != NULL) {
        MFObservedOriginalDouyinChatsUpdated(manager, selector, chats);
    }
    MFPlatformQuickReplyHookCoordinator *coordinator = MFObservedHookCoordinator();
    id<MFPlatformQuickReplyHookCoordinatorSink> sink = coordinator.sink;
    if (coordinator.started && MFObservedDouyinChatsUpdatedAdmission && sink != nil &&
        [sink respondsToSelector:@selector(hookCoordinator:didObserveDouyinChatsDidUpdate:source:)]) {
        [sink hookCoordinator:coordinator didObserveDouyinChatsDidUpdate:manager source:@"chats-updated"];
    }
}

static void MFObservedDouyinChatsUpdatedLegacyHook(id manager, SEL selector,
                                                   id chats) {
    if (MFObservedOriginalDouyinChatsUpdatedLegacy != NULL) {
        MFObservedOriginalDouyinChatsUpdatedLegacy(manager, selector, chats);
    }
    MFPlatformQuickReplyHookCoordinator *coordinator = MFObservedHookCoordinator();
    id<MFPlatformQuickReplyHookCoordinatorSink> sink = coordinator.sink;
    if (coordinator.started && MFObservedDouyinChatsUpdatedLegacyAdmission && sink != nil &&
        [sink respondsToSelector:@selector(hookCoordinator:didObserveDouyinChatsDidUpdate:source:)]) {
        [sink hookCoordinator:coordinator didObserveDouyinChatsDidUpdate:manager source:@"chats-updated-legacy"];
    }
}

static void MFObservedDouyinDidLoadAllHook(id manager, SEL selector,
                                           id dataSource, id conversations) {
    if (MFObservedOriginalDouyinDidLoadAll != NULL) {
        MFObservedOriginalDouyinDidLoadAll(manager, selector, dataSource,
                                           conversations);
    }
    MFPlatformQuickReplyHookCoordinator *coordinator = MFObservedHookCoordinator();
    id<MFPlatformQuickReplyHookCoordinatorSink> sink = coordinator.sink;
    if (coordinator.started && MFObservedDouyinDidLoadAllAdmission && sink != nil &&
        [sink respondsToSelector:@selector(hookCoordinator:didObserveDouyinDidLoadAllWithManager:dataSource:conversations:)]) {
        [sink hookCoordinator:coordinator didObserveDouyinDidLoadAllWithManager:manager dataSource:dataSource conversations:conversations];
    }
}

static void MFObservedQQGroupRemoteNotificationOpenHook(
    Class receiver, SEL selector, BOOL isInGroupAssistant, id groupCode,
    uint64_t routeType, BOOL jumpGroupGuild, id bodyContent, id userInfo) {
    MFPlatformQuickReplyHookCoordinator *coordinator = MFObservedHookCoordinator();
    id<MFPlatformQuickReplyHookCoordinatorSink> sink = coordinator.sink;
    uint64_t sequence = 0;
    if (coordinator.started && MFObservedQQGroupRemoteNotificationOpenAdmission &&
        sink != nil && [sink respondsToSelector:@selector(hookCoordinator:willObserveQQGroupRemoteNotificationWithIsInGroupAssistant:groupCode:type:jumpGroupGuild:bodyContent:userInfo:)]) {
        sequence = [sink hookCoordinator:coordinator
            willObserveQQGroupRemoteNotificationWithIsInGroupAssistant:isInGroupAssistant
            groupCode:groupCode type:routeType jumpGroupGuild:jumpGroupGuild
            bodyContent:bodyContent userInfo:userInfo];
    }
    BOOL originalReady = MFObservedOriginalQQGroupRemoteNotificationOpen != NULL;
    if (originalReady) {
        MFObservedOriginalQQGroupRemoteNotificationOpen(
            receiver, selector, isInGroupAssistant, groupCode, routeType,
            jumpGroupGuild, bodyContent, userInfo);
    }
    MFVerboseLog(@"[MeiFlow] qq-group-notification-parameter event=forwarded sequence=%llu originalForwarded=%d main=%d groupCodeValueLogged=0 identityLogged=0 payloadLogged=0 selectorInvokedByProbe=0 navigationMutated=0",
          (unsigned long long)sequence, originalReady, NSThread.isMainThread);
}

@implementation MFPlatformQuickReplyHookCoordinator

+ (instancetype)sharedCoordinator {
    static MFPlatformQuickReplyHookCoordinator *coordinator;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ coordinator = [self new]; });
    return coordinator;
}

- (void)startForPlatform:(MFQuickReplyPlatform)platform
       bundleIdentifier:(NSString *)bundleIdentifier
       processGeneration:(NSString *)processGeneration
                    sink:(id<MFPlatformQuickReplyHookCoordinatorSink>)sink {
    NSAssert(NSThread.isMainThread, @"Hook coordinator starts on main.");
    if (!NSThread.isMainThread || platform == MFQuickReplyPlatformUnknown ||
        processGeneration.length == 0 || self.started) {
        return;
    }
    self.platform = platform;
    self.bundleIdentifier = [bundleIdentifier copy] ?: @"";
    self.processGeneration = [processGeneration copy];
    self.sink = sink;
    self.hookGeneration += 1;
    self.retryAttempt = 0;
    self.retryScheduled = NO;
    self.started = YES;
    [self installHooksAttempt:0];
    [self ensureQQGroupRemoteNotificationParameterProbeIfPossible];
}

- (void)stop {
    NSAssert(NSThread.isMainThread, @"Hook coordinator stops on main.");
    if (!NSThread.isMainThread) return;
    self.started = NO;
    self.sink = nil;
    self.processGeneration = nil;
    self.hookGeneration += 1;
    self.retryScheduled = NO;
}

- (BOOL)isAdmittedForHookKind:(MFPlatformQuickReplyHookKind)kind {
    switch (kind) {
        case MFPlatformQuickReplyHookKindViewWillAppear: return MFObservedOriginalViewWillAppear != NULL;
        case MFPlatformQuickReplyHookKindViewDidAppear: return MFObservedOriginalViewDidAppear != NULL;
        case MFPlatformQuickReplyHookKindQQCollectionSelection: return MFObservedQQCollectionSelectAdmission;
        case MFPlatformQuickReplyHookKindQQAvatarListBind: return MFObservedQQAvatarListBindAdmission;
        case MFPlatformQuickReplyHookKindQQAvatarLoad: return MFObservedQQAvatarLoadAdmission;
        case MFPlatformQuickReplyHookKindDouyinSelection: return MFObservedDouyinSelectAdmission;
        case MFPlatformQuickReplyHookKindDouyinListUpdate: return MFObservedDouyinListUpdateAdmission;
        case MFPlatformQuickReplyHookKindDouyinChatsUpdatedLegacy: return MFObservedDouyinChatsUpdatedLegacyAdmission;
        case MFPlatformQuickReplyHookKindDouyinChatsUpdated: return MFObservedDouyinChatsUpdatedAdmission;
        case MFPlatformQuickReplyHookKindDouyinDidLoadAll: return MFObservedDouyinDidLoadAllAdmission;
        case MFPlatformQuickReplyHookKindQQGroupRemoteNotification: return MFObservedQQGroupRemoteNotificationOpenAdmission;
    }
    return NO;
}

- (void)installHooksAttempt:(NSUInteger)attempt {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self installHooksAttempt:attempt]; });
        return;
    }
    if (!self.started || attempt > 8) return;
    self.retryAttempt = attempt;
    if (MFObservedOriginalViewWillAppear == NULL) {
        MFPrivateABIInstallHook(@"platform-quick-reply-hook-coordinator", UIViewController.class, @selector(viewWillAppear:),
                        (IMP)MFObservedViewWillAppearHook,
                        (IMP *)&MFObservedOriginalViewWillAppear);
    }
    if (MFObservedOriginalViewDidAppear == NULL) {
        MFPrivateABIInstallHook(@"platform-quick-reply-hook-coordinator", UIViewController.class, @selector(viewDidAppear:),
                        (IMP)MFObservedViewDidAppearHook,
                        (IMP *)&MFObservedOriginalViewDidAppear);
    }
    BOOL complete = MFObservedOriginalViewWillAppear != NULL &&
        MFObservedOriginalViewDidAppear != NULL;
    if (self.platform == MFQuickReplyPlatformQQ) {
        MFQQDisplayCapabilityRegistry *capabilities =
            [MFQQDisplayCapabilityRegistry resolveCurrentRuntime];
        id<MFPlatformQuickReplyHookCoordinatorSink> sink = self.sink;
        if (sink != nil && [sink respondsToSelector:@selector(hookCoordinator:didResolveQQDisplayCapabilities:)]) {
            [sink hookCoordinator:self didResolveQQDisplayCapabilities:capabilities];
        }
        Class avatarViewClass = NSClassFromString(MFObservedQQProAvatarViewClass);
        SEL bindSelector = NSSelectorFromString(@"msgListCellSetDataWithPeerUin:chatType:");
        IMP bindImplementation = [capabilities implementationForCapability:MFQQDisplayCapabilityAvatarListBind];
        if (bindImplementation != NULL && MFObservedOriginalQQAvatarListBind == NULL) {
            MFPrivateABIInstallHook(@"platform-quick-reply-hook-coordinator", avatarViewClass, bindSelector, (IMP)MFObservedQQAvatarListBindHook,
                            (IMP *)&MFObservedOriginalQQAvatarListBind);
            Method installed = class_getInstanceMethod(avatarViewClass, bindSelector);
            MFObservedQQAvatarListBindAdmission = MFObservedIMPMatches((IMP)MFObservedOriginalQQAvatarListBind, bindImplementation) && installed != NULL && MFObservedIMPMatches(method_getImplementation(installed), (IMP)MFObservedQQAvatarListBindHook);
        }
        SEL loadSelector = NSSelectorFromString(@"loadAvatarWithIdentity:type:sceneId:size:shape:param:");
        IMP loadImplementation = [capabilities implementationForCapability:MFQQDisplayCapabilityAvatarLoad];
        if (loadImplementation != NULL && MFObservedOriginalQQAvatarLoad == NULL) {
            MFPrivateABIInstallHook(@"platform-quick-reply-hook-coordinator", avatarViewClass, loadSelector, (IMP)MFObservedQQAvatarLoadHook,
                            (IMP *)&MFObservedOriginalQQAvatarLoad);
            Method installed = class_getInstanceMethod(avatarViewClass, loadSelector);
            MFObservedQQAvatarLoadAdmission = MFObservedIMPMatches((IMP)MFObservedOriginalQQAvatarLoad, loadImplementation) && installed != NULL && MFObservedIMPMatches(method_getImplementation(installed), (IMP)MFObservedQQAvatarLoadHook);
        }
        MFObservedQQAvatarGetImageImplementation = [capabilities implementationForCapability:MFQQDisplayCapabilityAvatarShownImage];
        MFObservedQQAvatarGetImageAdmission = MFObservedQQAvatarGetImageImplementation != NULL;
        complete = complete && MFObservedQQAvatarListBindAdmission && MFObservedQQAvatarLoadAdmission;
    } else if (self.platform == MFQuickReplyPlatformDouyin) {
        Class listClass = NSClassFromString(MFObservedDouyinListController);
        SEL selectSelector = NSSelectorFromString(@"adapter_tableView:didSelectRowAtIndexPath:isFromAvatar:");
        IMP selection = NULL;
        BOOL selectContract = MFObservedMethodContract(listClass, selectSelector, "v36@0:8@16@24B32", @"AwemeCore", MFObservedDouyinSelectOffset, &selection);
        if (selectContract && MFObservedOriginalDouyinSelect == NULL) {
            MFPrivateABIInstallHook(@"platform-quick-reply-hook-coordinator", listClass, selectSelector, (IMP)MFObservedDouyinSelectHook, (IMP *)&MFObservedOriginalDouyinSelect);
            Method installed = class_getInstanceMethod(listClass, selectSelector);
            MFObservedDouyinSelectAdmission = MFObservedIMPMatches((IMP)MFObservedOriginalDouyinSelect, selection) && installed != NULL && MFObservedIMPMatches(method_getImplementation(installed), (IMP)MFObservedDouyinSelectHook);
        }
        SEL listSelector = NSSelectorFromString(@"setChatList:");
        IMP listImplementation = NULL;
        BOOL listContract = MFObservedMethodContract(listClass, listSelector, "v24@0:8@16", @"AwemeCore", MFObservedDouyinListSetChatListOffset, &listImplementation);
        if (listContract && MFObservedOriginalDouyinListSetChatList == NULL) {
            MFPrivateABIInstallHook(@"platform-quick-reply-hook-coordinator", listClass, listSelector, (IMP)MFObservedDouyinListSetChatListHook, (IMP *)&MFObservedOriginalDouyinListSetChatList);
            Method installed = class_getInstanceMethod(listClass, listSelector);
            MFObservedDouyinListUpdateAdmission = MFObservedIMPMatches((IMP)MFObservedOriginalDouyinListSetChatList, listImplementation) && installed != NULL && MFObservedIMPMatches(method_getImplementation(installed), (IMP)MFObservedDouyinListSetChatListHook);
        }
        Class managerClass = NSClassFromString(MFObservedDouyinGlobalChatManagerClass);
        SEL legacySelector = NSSelectorFromString(@"p_notifyChatsUpdated:");
        IMP legacyImplementation = NULL;
        BOOL legacyContract = MFObservedMethodContract(managerClass, legacySelector, "v24@0:8@16", @"AwemeCore", MFObservedDouyinChatsUpdatedLegacyOffset, &legacyImplementation);
        if (legacyContract && MFObservedOriginalDouyinChatsUpdatedLegacy == NULL) {
            MFPrivateABIInstallHook(@"platform-quick-reply-hook-coordinator", managerClass, legacySelector, (IMP)MFObservedDouyinChatsUpdatedLegacyHook, (IMP *)&MFObservedOriginalDouyinChatsUpdatedLegacy);
            Method installed = class_getInstanceMethod(managerClass, legacySelector);
            MFObservedDouyinChatsUpdatedLegacyAdmission = MFObservedIMPMatches((IMP)MFObservedOriginalDouyinChatsUpdatedLegacy, legacyImplementation) && installed != NULL && MFObservedIMPMatches(method_getImplementation(installed), (IMP)MFObservedDouyinChatsUpdatedLegacyHook);
        }
        SEL updatedSelector = NSSelectorFromString(@"p_notifyChatsUpdated_new:");
        IMP updatedImplementation = NULL;
        BOOL updatedContract = MFObservedMethodContract(managerClass, updatedSelector, "v24@0:8@16", @"AwemeCore", MFObservedDouyinChatsUpdatedOffset, &updatedImplementation);
        if (updatedContract && MFObservedOriginalDouyinChatsUpdated == NULL) {
            MFPrivateABIInstallHook(@"platform-quick-reply-hook-coordinator", managerClass, updatedSelector, (IMP)MFObservedDouyinChatsUpdatedHook, (IMP *)&MFObservedOriginalDouyinChatsUpdated);
            Method installed = class_getInstanceMethod(managerClass, updatedSelector);
            MFObservedDouyinChatsUpdatedAdmission = MFObservedIMPMatches((IMP)MFObservedOriginalDouyinChatsUpdated, updatedImplementation) && installed != NULL && MFObservedIMPMatches(method_getImplementation(installed), (IMP)MFObservedDouyinChatsUpdatedHook);
        }
        SEL allSelector = NSSelectorFromString(@"conversationDataSource:didLoadAllConversations:");
        IMP allImplementation = NULL;
        BOOL allContract = MFObservedMethodContract(managerClass, allSelector, "v32@0:8@16@24", @"AwemeCore", MFObservedDouyinDidLoadAllOffset, &allImplementation);
        if (allContract && MFObservedOriginalDouyinDidLoadAll == NULL) {
            MFPrivateABIInstallHook(@"platform-quick-reply-hook-coordinator", managerClass, allSelector, (IMP)MFObservedDouyinDidLoadAllHook, (IMP *)&MFObservedOriginalDouyinDidLoadAll);
            Method installed = class_getInstanceMethod(managerClass, allSelector);
            MFObservedDouyinDidLoadAllAdmission = MFObservedIMPMatches((IMP)MFObservedOriginalDouyinDidLoadAll, allImplementation) && installed != NULL && MFObservedIMPMatches(method_getImplementation(installed), (IMP)MFObservedDouyinDidLoadAllHook);
        }
        complete = complete && MFObservedDouyinSelectAdmission && MFObservedDouyinListUpdateAdmission && MFObservedDouyinChatsUpdatedLegacyAdmission && MFObservedDouyinChatsUpdatedAdmission && MFObservedDouyinDidLoadAllAdmission;
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=hook-install platform=%@ attempt=%lu complete=%d identityLogged=0", MFQuickReplyPlatformIdentifier(self.platform), (unsigned long)attempt, complete);
    if (!complete && attempt < 8 && !self.retryScheduled) {
        self.retryScheduled = YES;
        uint64_t generation = self.hookGeneration;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            self.retryScheduled = NO;
            if (self.started && self.hookGeneration == generation) [self installHooksAttempt:attempt + 1];
        });
    }
}

- (void)ensureQQCollectionSelectionHookForDelegate:(id)delegate owner:(Class)owner selector:(SEL)selector implementation:(IMP)implementation {
    if (!self.started || self.platform != MFQuickReplyPlatformQQ || owner == Nil || selector == NULL || implementation == NULL || MFObservedQQCollectionSelectAdmission || MFObservedOriginalQQCollectionSelect != NULL) return;
    MFPrivateABIInstallHook(@"platform-quick-reply-hook-coordinator", owner, selector, (IMP)MFObservedQQCollectionSelectHook, (IMP *)&MFObservedOriginalQQCollectionSelect);
    Method installed = class_getInstanceMethod(owner, selector);
    MFObservedQQCollectionSelectAdmission = MFObservedIMPMatches((IMP)MFObservedOriginalQQCollectionSelect, implementation) && installed != NULL && MFObservedIMPMatches(method_getImplementation(installed), (IMP)MFObservedQQCollectionSelectHook);
}

- (void)ensureQQGroupRemoteNotificationParameterProbeIfPossible {
    if (!self.started || self.platform != MFQuickReplyPlatformQQ || MFObservedQQGroupRemoteNotificationOpenAdmission) return;
    Class owner = NSClassFromString(MFObservedQQGroupRemoteNotificationHandlerClass);
    Class metaClass = object_getClass(owner);
    SEL selector = NSSelectorFromString(@"openAIOWithIsInGroupAssistant:groupCode:type:jumpGroupGuild:bodyContent:userInfo:");
    MFObservedDynamicMethodEvidence evidence = MFObservedCollectDynamicMethodEvidence(metaClass, selector, "v56@0:8B16@20Q28B36@40@48", 8, @"QQ");
    if (!evidence.dynamicContractReady) return;
    MFPrivateABIInstallHook(@"platform-quick-reply-hook-coordinator", metaClass, selector, (IMP)MFObservedQQGroupRemoteNotificationOpenHook, (IMP *)&MFObservedOriginalQQGroupRemoteNotificationOpen);
    Method installed = class_getInstanceMethod(metaClass, selector);
    MFObservedQQGroupRemoteNotificationOpenAdmission = MFObservedIMPMatches((IMP)MFObservedOriginalQQGroupRemoteNotificationOpen, evidence.implementation) && installed != NULL && MFObservedIMPMatches(method_getImplementation(installed), (IMP)MFObservedQQGroupRemoteNotificationOpenHook);
    if (!MFObservedQQGroupRemoteNotificationInstallLogged) {
        MFObservedQQGroupRemoteNotificationInstallLogged = YES;
        NSLog(@"[MeiFlow] qq-group-notification-parameter event=installed owner=GroupRemoteNotificationHandler classMethod=1 methodPresent=%d directOwnerMatches=%d typeMatches=%d argumentCountMatches=%d imageMatches=%d admitted=%d expectedArguments=8 expectedTypes=v56@0:8B16@20Q28B36@40@48 versionRead=0 offsetGated=0 selectorInvokedByProbe=0 receiverRead=0 identityLogged=0 payloadLogged=0 navigationMutated=0", evidence.methodPresent, evidence.directOwnerMatches, evidence.typeMatches, evidence.argumentCountMatches, evidence.imageMatches, MFObservedQQGroupRemoteNotificationOpenAdmission);
    }
}

- (nullable UIImage *)shownImageForQQAvatarView:(id)view {
    if (!MFObservedQQAvatarGetImageAdmission || MFObservedQQAvatarGetImageImplementation == NULL || ![view isKindOfClass:NSClassFromString(MFObservedQQProAvatarViewClass)]) return nil;
    @try {
        id image = ((id (*)(id, SEL))(void *)MFObservedQQAvatarGetImageImplementation)(view, NSSelectorFromString(@"getShowedImage"));
        return [image isKindOfClass:UIImage.class] ? image : nil;
    } @catch (__unused NSException *exception) { return nil; }
}

- (void)invokeAdmittedQQAvatarListBindForView:(id)view peerUIN:(id)peerUIN chatType:(int)chatType {
    if (!self.started || !MFObservedQQAvatarListBindAdmission || MFObservedOriginalQQAvatarListBind == NULL) return;
    MFObservedOriginalQQAvatarListBind(view, NSSelectorFromString(@"msgListCellSetDataWithPeerUin:chatType:"), peerUIN, chatType);
}

- (void)invokeAdmittedQQAvatarLoadForView:(id)view identity:(id)identity type:(int64_t)type sceneID:(int64_t)sceneID size:(int64_t)size shape:(int64_t)shape parameter:(id)parameter {
    if (!self.started || !MFObservedQQAvatarLoadAdmission || MFObservedOriginalQQAvatarLoad == NULL) return;
    MFObservedOriginalQQAvatarLoad(view, NSSelectorFromString(@"loadAvatarWithIdentity:type:sceneId:size:shape:param:"), identity, type, sceneID, size, shape, parameter);
}

- (const void *)keyForAssociationKind:(MFPlatformQuickReplyHookAssociationKind)kind {
    switch (kind) {
        case MFPlatformQuickReplyHookAssociationKindAvatarCaptureHandler: return MFObservedAvatarCaptureHandlerKey;
        case MFPlatformQuickReplyHookAssociationKindQQAvatarBindingContext: return MFObservedQQAvatarBindingContextKey;
        case MFPlatformQuickReplyHookAssociationKindQQAvatarProductionLoad: return MFObservedQQAvatarProductionLoadKey;
        case MFPlatformQuickReplyHookAssociationKindQQAvatarNaturalBinding: return MFObservedQQAvatarNaturalBindingKey;
        case MFPlatformQuickReplyHookAssociationKindQQAvatarSpikeNaturalBinding: return MFObservedQQAvatarSpikeNaturalBindingKey;
        case MFPlatformQuickReplyHookAssociationKindQQAvatarControlledSpike: return MFObservedQQAvatarControlledSpikeKey;
    }
    return NULL;
}

- (void)setAssociationValue:(id)value forView:(id)view kind:(MFPlatformQuickReplyHookAssociationKind)kind {
    const void *key = [self keyForAssociationKind:kind];
    if (view != nil && key != NULL) objc_setAssociatedObject(view, key, value, kind == MFPlatformQuickReplyHookAssociationKindAvatarCaptureHandler ? OBJC_ASSOCIATION_COPY_NONATOMIC : OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (id)associationValueForView:(id)view kind:(MFPlatformQuickReplyHookAssociationKind)kind {
    const void *key = [self keyForAssociationKind:kind];
    return view != nil && key != NULL ? objc_getAssociatedObject(view, key) : nil;
}

- (void)clearAssociationForView:(id)view kind:(MFPlatformQuickReplyHookAssociationKind)kind {
    [self setAssociationValue:nil forView:view kind:kind];
}

- (nullable Class)douyinAvatarCaptureViewClass {
    static Class captureClass;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class baseClass = NSClassFromString(@"AWEIMCacheableImageView");
        Method setter = baseClass == Nil ? NULL : class_getInstanceMethod(baseClass, @selector(setImage:));
        const char *types = setter == NULL ? NULL : method_getTypeEncoding(setter);
        if (baseClass == Nil || ![baseClass isSubclassOfClass:UIImageView.class] || types == NULL || strcmp(types, "v24@0:8@16") != 0) return;
        captureClass = objc_allocateClassPair(baseClass, "MFObservedDouyinAvatarCaptureView", 0);
        if (captureClass == Nil || !class_addMethod(captureClass, @selector(setImage:), (IMP)MFObservedAvatarCaptureSetImage, types)) {
            if (captureClass != Nil) objc_disposeClassPair(captureClass);
            captureClass = Nil;
            return;
        }
        objc_registerClassPair(captureClass);
    });
    return captureClass;
}

- (void)cancelDouyinAvatarCaptureView:(UIImageView *)view {
    Class owner = NSClassFromString(@"AWEIMCacheableImageView");
    SEL selector = NSSelectorFromString(@"im_cancelImageLoad");
    IMP implementation = NULL;
    if (view == nil || !MFObservedMethodContract(owner, selector, "v16@0:8", @"AwemeCore", MFObservedDouyinAvatarCancelOffset, &implementation) || ![view isKindOfClass:owner]) return;
    @try { ((void (*)(id, SEL))(void *)implementation)(view, selector); } @catch (__unused NSException *exception) {}
}

@end
