#import "MFAppShortcutPerformer.h"
#import "../../Runtime/MFPrivateABI.h"
#import "../../Runtime/MFVerboseLogging.h"
#import "../Shared/MFQuickReplyVisibleSurface.h"
#import "MFPlatformQuickReplyRuntime.h"
#import "MFPlatformObservedABIConstants.h"
#import "MFPlatformNativeAccess.h"

#import "../Shared/MFPlatformQuickReplyTransport.h"
#import "../Shared/MFQuickReplyDockDemand.h"
#import "MFPlatformConversationABIDiagnosticProbe.h"
#import "../Shared/MFABIContractMetadata.h"
#import "../Shared/MFABICapabilityResolver.h"
#import "MFDouyinInventoryRefreshPolicy.h"
#import "MFDouyinInventoryCache.h"
#import "../Shared/MFDouyinSessionIdentity.h"
#import "../Shared/MFQuickReplyPseudonymKeyMaterial.h"
#import "MFDouyinRuntimeCapability.h"
#import "../Shared/MFNotificationIdentityChallenge.h"
#import "MFQQNotificationIdentityActivationPolicy.h"
#import "../Shared/MFNotificationIdentityMaterial.h"
#import "MFQQDisplayCapabilityRegistry+Private.h"
#import "MFQQAvatarParameterBuilder.h"
#import "MFQQInventoryRefreshPolicy.h"
#import "MFQQRemoteNotificationRoute.h"
#import "MFQQLiveDisplayNativeKey.h"
#import "MFQQStableSessionPseudonym.h"
#import "../Shared/MFQuickReplyLiveDisplayState.h"
#import "../Shared/MFQuickReplyPlatform.h"
#import "../Shared/MFQuickReplyLimits.h"
#import "MFGlobalDockActivationCoordinator.h"
#import "MFQuickReplyRuntimeValues.h"
#import "MFPlatformQuickReplyHookCoordinator.h"

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <CommonCrypto/CommonDigest.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <string.h>
#include <limits.h>
#include <math.h>
#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif
#if __has_include(<substrate.h>)
#import <substrate.h>
#else
#endif

static NSUInteger const MFObservedMaximumAvatarDownloadBytes = 1024 * 1024;
static NSUInteger const MFObservedMaximumConcurrentAvatarLoads = 2;
static NSUInteger const MFQQProductionMaximumConcurrentAvatarLoads = 4;
static NSTimeInterval const MFObservedActivationDeadlineSeconds =
    MFQuickReplyActivationSettleSeconds;
static NSTimeInterval const MFObservedAvatarRepublishDebounce = 0.75;
static NSTimeInterval const MFObservedAvatarRepublishMaximumLatency = 2.0;
static NSTimeInterval const MFObservedDouyinNativeAvatarTimeout = 12.0;
static NSTimeInterval const MFObservedUnreadDiagnosticDebounce = 0.18;
static NSTimeInterval const MFObservedQQLiveRefreshDebounce = 0.25;
static NSTimeInterval const MFObservedQQLiveRefreshMaximumLatency = 1.0;

#import "MFPlatformQuickReplyRuntime+Private.h"

@implementation MFPlatformQuickReplySession
@end

@implementation MFQQProductionAvatarLoadTask
@end

static BOOL MFObservedQQCommonUtilRouteContract(Class *routeClassOut,
                                                SEL *routeSelectorOut,
                                                IMP *implementationOut) {
    if (routeClassOut != NULL) {
        *routeClassOut = Nil;
    }
    if (routeSelectorOut != NULL) {
        *routeSelectorOut = NULL;
    }
    if (implementationOut != NULL) {
        *implementationOut = NULL;
    }
    Class routeClass = NSClassFromString(@"RemoteNotificationCommonUtil");
    Class routeMetaClass = object_getClass(routeClass);
    SEL routeSelector = NSSelectorFromString(@"jumpToAIOVC:originType:");
    Method routeMethod = routeMetaClass == Nil ? NULL :
        class_getInstanceMethod(routeMetaClass, routeSelector);
    const char *routeTypes = routeMethod == NULL ? NULL :
        method_getTypeEncoding(routeMethod);
    IMP routeImplementation = routeMethod == NULL ? NULL :
        method_getImplementation(routeMethod);
    BOOL routeHookReady =
        [[MFQQRemoteNotificationRoute sharedProbe]
            isBasicRouteInstalled];
    BOOL ready = routeClass != Nil && routeMetaClass != Nil &&
        routeMethod != NULL && routeTypes != NULL &&
        strcmp(routeTypes, "v32@0:8@16Q24") == 0 &&
        method_getNumberOfArguments(routeMethod) == 4 &&
        MFObservedMethodOwner(routeMetaClass, routeSelector) ==
            routeMetaClass &&
        routeImplementation != NULL && routeHookReady;
    if (ready) {
        if (routeClassOut != NULL) {
            *routeClassOut = routeClass;
        }
        if (routeSelectorOut != NULL) {
            *routeSelectorOut = routeSelector;
        }
        if (implementationOut != NULL) {
            *implementationOut = routeImplementation;
        }
    }
    return ready;
}

static BOOL MFObservedQQGroupProductionRouteContract(
    Class *routeClassOut,
    SEL *routeSelectorOut,
    IMP *implementationOut
) {
    if (routeClassOut != NULL) {
        *routeClassOut = Nil;
    }
    if (routeSelectorOut != NULL) {
        *routeSelectorOut = NULL;
    }
    if (implementationOut != NULL) {
        *implementationOut = NULL;
    }
    Class routeClass = NSClassFromString(
        MFObservedQQGroupRemoteNotificationHandlerClass);
    Class routeMetaClass = object_getClass(routeClass);
    SEL routeSelector = NSSelectorFromString(
        @"jumpToGroupAIOVCWithGroupCode:originType:jumpGroupGuild:bodyContent:userInfo:");
    MFObservedDynamicMethodEvidence evidence =
        MFObservedCollectDynamicMethodEvidence(
            routeMetaClass, routeSelector,
            "v52@0:8@16Q24B32@36@44", 7, @"QQ");
    if (!evidence.dynamicContractReady) {
        return NO;
    }
    if (routeClassOut != NULL) {
        *routeClassOut = routeClass;
    }
    if (routeSelectorOut != NULL) {
        *routeSelectorOut = routeSelector;
    }
    if (implementationOut != NULL) {
        *implementationOut = evidence.implementation;
    }
    return YES;
}

// "My Computer" is opened the way QQ opens it after something was sent to it:
// a transfer manager made for that chat pushes the chat. Calibrated on QQ
// 9.3.86 (2026-11-20): with another chat open it returns to the list first,
// as QQ's notification jumps do, and it pushes onto the navigation the user
// is looking at.
static BOOL MFObservedQQDataLineRouteContract(Class *managerClassOut,
                                              IMP *createOut,
                                              IMP *pushOut) {
    Class managerClass = NSClassFromString(MFObservedQQDataLineManagerClass);
    MFObservedDynamicMethodEvidence create =
        MFObservedCollectDynamicMethodEvidence(
            object_getClass(managerClass),
            NSSelectorFromString(@"initWithUid:"), "@24@0:8@16", 3, @"QQ");
    MFObservedDynamicMethodEvidence push =
        MFObservedCollectDynamicMethodEvidence(
            managerClass, NSSelectorFromString(@"pushDatalineAIO"),
            "@16@0:8", 2, @"QQ");
    BOOL ready = managerClass != Nil && create.dynamicContractReady &&
        push.dynamicContractReady;
    if (managerClassOut != NULL) {
        *managerClassOut = ready ? managerClass : Nil;
    }
    if (createOut != NULL) {
        *createOut = ready ? create.implementation : NULL;
    }
    if (pushOut != NULL) {
        *pushOut = ready ? push.implementation : NULL;
    }
    return ready;
}

static BOOL MFObservedQQInvokeDataLineRoute(NSString *peerUID) {
    Class managerClass = Nil;
    IMP create = NULL;
    IMP push = NULL;
    if (peerUID.length == 0 ||
        !MFObservedQQDataLineRouteContract(&managerClass, &create, &push)) {
        return NO;
    }
    // A class method: despite its name it is not in ARC's init family and
    // returns an object the caller does not own (measured on the device: gone
    // after the autorelease pool), so nothing is transferred here.
    id manager = ((id (*)(Class, SEL, id))(void *)create)(
        managerClass, NSSelectorFromString(@"initWithUid:"), peerUID);
    if (![manager isKindOfClass:managerClass]) {
        return NO;
    }
    ((id (*)(id, SEL))(void *)push)(
        manager, NSSelectorFromString(@"pushDatalineAIO"));
    return YES;
}

static void MFObservedQQRecentListChanged(id listener,
                                          SEL selector,
                                          id first,
                                          id second,
                                          id third) {
    (void)listener;
    (void)selector;
    [[MFPlatformQuickReplyRuntime sharedRuntime]
        noteQQRecentContactDiagnosticEvent:@"list-changed"
                            argumentPresent:first != nil || second != nil ||
                                third != nil];
}

static void MFObservedQQRecentListChangedV2(id listener,
                                            SEL selector,
                                            id first,
                                            unsigned int sequence) {
    (void)listener;
    (void)selector;
    (void)sequence;
    [[MFPlatformQuickReplyRuntime sharedRuntime]
        noteQQRecentContactDiagnosticEvent:@"list-changed-v2"
                            argumentPresent:first != nil];
}

static void MFObservedQQRecentNotification(id listener,
                                           SEL selector,
                                           id first,
                                           id second,
                                           unsigned int sequence) {
    (void)listener;
    (void)selector;
    (void)sequence;
    [[MFPlatformQuickReplyRuntime sharedRuntime]
        noteQQRecentContactDiagnosticEvent:@"notification"
                            argumentPresent:first != nil || second != nil];
}

static void MFObservedQQUnreadCountUpdate(id listener,
                                          SEL selector,
                                          id unreadCount) {
    (void)listener;
    (void)selector;
    [[MFPlatformQuickReplyRuntime sharedRuntime]
        noteQQRecentContactDiagnosticEvent:@"unread-count"
                            argumentPresent:unreadCount != nil];
}

static void MFObservedQQDeletedContacts(id listener,
                                        SEL selector,
                                        id contacts) {
    (void)listener;
    (void)selector;
    [[MFPlatformQuickReplyRuntime sharedRuntime]
        noteQQRecentContactDiagnosticEvent:@"contacts-deleted"
                            argumentPresent:contacts != nil];
}

static Class MFObservedQQDiagnosticListenerClass(void) {
    static Class listenerClass;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        listenerClass = NSClassFromString(
            @"MFObservedQQRecentContactDiagnosticListener");
        if (listenerClass != Nil) {
            return;
        }
        listenerClass = objc_allocateClassPair(
            NSObject.class,
            "MFObservedQQRecentContactDiagnosticListener",
            0);
        if (listenerClass == Nil ||
            !class_addMethod(listenerClass,
                NSSelectorFromString(
                    @"onRecentContactListChanged:changedList:extraData:"),
                (IMP)MFObservedQQRecentListChanged,
                "v40@0:8@16@24@32") ||
            !class_addMethod(listenerClass,
                NSSelectorFromString(@"onRecentContactListChangedVer2:seq:"),
                (IMP)MFObservedQQRecentListChangedV2,
                "v28@0:8@16I24") ||
            !class_addMethod(listenerClass,
                NSSelectorFromString(
                    @"onRecentContactNotification:commonInfo:seq:"),
                (IMP)MFObservedQQRecentNotification,
                "v36@0:8@16@24I32") ||
            !class_addMethod(listenerClass,
                NSSelectorFromString(@"onMsgUnreadCountUpdate:"),
                (IMP)MFObservedQQUnreadCountUpdate,
                "v24@0:8@16") ||
            !class_addMethod(listenerClass,
                NSSelectorFromString(@"onDeletedContactsNotify:"),
                (IMP)MFObservedQQDeletedContacts,
                "v24@0:8@16")) {
            if (listenerClass != Nil) {
                objc_disposeClassPair(listenerClass);
            }
            listenerClass = Nil;
            return;
        }
        Protocol *protocol = NSProtocolFromString(
            MFObservedQQRecentListenerProtocol);
        if (protocol != nil) {
            class_addProtocol(listenerClass, protocol);
        }
        objc_registerClassPair(listenerClass);
    });
    return listenerClass;
}

static BOOL MFPlatformRuntimeHostMatches(
    NSString **bundleIdentifier,
    MFQuickReplyPlatform *platformOut
) {
    NSString *bundle = NSBundle.mainBundle.bundleIdentifier ?: @"";
    MFQuickReplyPlatform platform =
        MFQuickReplyPlatformFromBundleIdentifier(bundle);
    BOOL matched = MFQuickReplyCurrentProcessMatchesPlatform(platform) &&
        (platform == MFQuickReplyPlatformQQ ||
         platform == MFQuickReplyPlatformDouyin);
    if (!matched) {
        return NO;
    }
    if (bundleIdentifier != NULL) {
        *bundleIdentifier = bundle;
    }
    if (platformOut != NULL) {
        *platformOut = platform;
    }
    return YES;
}

// Identity/string normalization is owned by MFQuickReplyRuntimeValues;
// this runtime keeps only platform ABI readers and mutable session state.

// Nickname and URL normalization are value policies, not runtime ownership.

// 2026-11-27: only an App the user is looking at holds its inventory back for
// a Dock host (MFQuickReplyLivePublication.inc). In the background it
// publishes as before 1.0.4-015, so SpringBoard's unread marks stay the App's
// own and the Dock opens current.
static BOOL MFObservedApplicationInForeground(void) {
    UIApplication *application = UIApplication.sharedApplication;
    return application == nil ||
        application.applicationState != UIApplicationStateBackground;
}

// QQ display selection and settle share visibility; native identity stays platform-specific.
static BOOL MFObservedQQChatControllerIsCurrentVisible(UIViewController *controller) {
    UIView *view = controller.viewIfLoaded;
    UIWindow *window = view.window;
    return controller != nil && view != nil && window != nil &&
        !view.hidden && view.alpha > 0.01 && !window.hidden && window.alpha > 0.01 &&
        window.windowScene != nil &&
        UIApplication.sharedApplication.applicationState == UIApplicationStateActive &&
        window.windowScene.activationState == UISceneActivationStateForegroundActive &&
        MFObservedCurrentVisibleController() == controller;
}

static NSArray<UIViewController *> *MFObservedContainedControllers(void) {
    NSMutableArray<UIViewController *> *queue = [NSMutableArray array];
    NSHashTable<UIViewController *> *visited = [NSHashTable
        hashTableWithOptions:NSHashTableObjectPointerPersonality];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) {
            continue;
        }
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.rootViewController != nil) {
                [queue addObject:window.rootViewController];
            }
        }
    }
    NSMutableArray<UIViewController *> *result = [NSMutableArray array];
    for (NSUInteger index = 0; index < queue.count && index < 96;
         index += 1) {
        UIViewController *controller = queue[index];
        if ([visited containsObject:controller]) {
            continue;
        }
        [visited addObject:controller];
        [result addObject:controller];
        if (controller.presentedViewController != nil && queue.count < 96) {
            [queue addObject:controller.presentedViewController];
        }
        if ([controller isKindOfClass:UINavigationController.class]) {
            UIViewController *visible =
                ((UINavigationController *)controller).visibleViewController;
            if (visible != nil && queue.count < 96) {
                [queue addObject:visible];
            }
        }
        if ([controller isKindOfClass:UITabBarController.class]) {
            UIViewController *selected =
                ((UITabBarController *)controller).selectedViewController;
            if (selected != nil && queue.count < 96) {
                [queue addObject:selected];
            }
        }
        for (UIViewController *child in controller.childViewControllers) {
            if (queue.count >= 96) {
                break;
            }
            [queue addObject:child];
        }
    }
    return result;
}

static BOOL MFObservedControllerContainsDescendant(
    UIViewController *root,
    UIViewController *target
) {
    if (root == nil || target == nil) {
        return NO;
    }
    NSMutableArray<UIViewController *> *queue =
        [NSMutableArray arrayWithObject:root];
    NSHashTable<UIViewController *> *visited = [NSHashTable
        hashTableWithOptions:NSHashTableObjectPointerPersonality];
    for (NSUInteger index = 0; index < queue.count && index < 64;
         index += 1) {
        UIViewController *controller = queue[index];
        if ([visited containsObject:controller]) {
            continue;
        }
        [visited addObject:controller];
        if (controller == target) {
            return YES;
        }
        for (UIViewController *child in controller.childViewControllers) {
            if (queue.count >= 64) {
                break;
            }
            [queue addObject:child];
        }
    }
    return NO;
}

@implementation MFPlatformQuickReplyRuntime

- (void)hookCoordinator:(id)coordinator
    didResolveQQDisplayCapabilities:(MFQQDisplayCapabilityRegistry *)capabilities {
    (void)coordinator;
    self.qqAdapter.qqDisplayCapabilities = capabilities;
}

- (void)hookCoordinator:(id)coordinator
    didObserveViewControllerWillAppear:(UIViewController *)controller
                              animated:(BOOL)animated {
    (void)coordinator;
    (void)animated;
    if (self.platform != MFQuickReplyPlatformQQ ||
        ![controller isKindOfClass:
            NSClassFromString(MFObservedQQRecentControllerClass)]) {
        return;
    }
    BOOL restored = [[MFGlobalDockActivationCoordinator sharedCoordinator]
        restoreOriginIfNavigationWillRevealRoot:
            controller.navigationController];
    if (!restored) return;
    [self publishQQLiveDisplaySessions];
    MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-return-origin-restored phase=before-list-appear selectedRepublished=1 identityLogged=0");
}

- (void)hookCoordinator:(id)coordinator
    didObserveViewControllerDidAppear:(UIViewController *)controller
                             animated:(BOOL)animated {
    (void)coordinator;
    (void)animated;
    // Each platform observes its own controllers (audit D6, second step).
    if ([self.platformIdentifier isEqualToString:@"qq"]) {
        [self.qqAdapter observeControllerDidAppear:controller];
    } else if ([self.platformIdentifier isEqualToString:@"douyin"]) {
        [self.douyinAdapter observeControllerDidAppear:controller];
    }
    [[MFPlatformConversationABIDiagnosticProbe sharedProbe]
        observeViewControllerDidAppear:controller];
    if (self.platform == MFQuickReplyPlatformQQ &&
        [controller isKindOfClass:
            NSClassFromString(MFObservedQQRecentControllerClass)]) {
        [self installQQGroupRemoteNotificationParameterProbeIfPossible];
        [[MFQQRemoteNotificationRoute sharedProbe]
            installIfPossible];
    }
    if (self.platform == MFQuickReplyPlatformQQ) {
        [[MFQQRemoteNotificationRoute sharedProbe]
            observeViewControllerDidAppear:controller];
    }
}

- (void)hookCoordinator:(id)coordinator
    willObserveQQCollectionSelection:(UICollectionView *)collectionView
                           indexPath:(NSIndexPath *)indexPath {
    (void)coordinator;
    [self.qqAdapter observeQQCollectionSelection:collectionView indexPath:indexPath];
}

- (void)hookCoordinator:(id)coordinator
    willObserveQQAvatarListBindForView:(id)view
                               peerUIN:(id)peerUIN
                              chatType:(int)chatType {
    (void)coordinator;
    MFQQInventoryRefreshDecision decision =
        MFQQInventoryRefreshDecisionMake(MFQQInventoryEventNaturalAvatarBind);
    if (decision.observeAvatarProvider) {
        [self.qqAdapter observeQQProductionAvatarNaturalBindForView:view
                                                   peerUIN:peerUIN
                                                  chatType:chatType];
    }
}

- (void)hookCoordinator:(id)coordinator
    didObserveQQAvatarListBindForView:(id)view
                    shownImageAvailable:(BOOL)shownImageAvailable {
    (void)coordinator;
    (void)view;
    (void)shownImageAvailable;
    MFQQInventoryRefreshDecision decision =
        MFQQInventoryRefreshDecisionMake(MFQQInventoryEventNaturalAvatarBind);
    if (decision.scheduleFullReplacement) {
        [self scheduleUnreadDiagnosticForSource:@"avatar-list-event"];
    }
}

- (void)hookCoordinator:(id)coordinator
    willObserveQQAvatarLoadForView:(id)view
                          identity:(id)identity
                              type:(int64_t)type
                           sceneID:(int64_t)sceneID
                              size:(int64_t)size
                             shape:(int64_t)shape
                         parameter:(id)parameter {
    (void)coordinator;
    BOOL productionLoad =
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            associationValueForView:view
            kind:MFPlatformQuickReplyHookAssociationKindQQAvatarProductionLoad] != nil;
    MFQQInventoryRefreshDecision decision =
        MFQQInventoryRefreshDecisionMake(productionLoad ?
            MFQQInventoryEventProductionAvatarLoad :
            MFQQInventoryEventNaturalAvatarLoad);
    if (decision.observeAvatarProvider) {
        [self.qqAdapter observeQQProductionAvatarNaturalLoadForView:view
                                                  identity:identity
                                                      type:type
                                                   sceneID:sceneID
                                                      size:size
                                                     shape:shape
                                                 parameter:parameter];
    }
}

- (void)hookCoordinator:(id)coordinator
    didObserveQQAvatarLoadForView:(id)view
               shownImageAvailable:(BOOL)shownImageAvailable {
    (void)coordinator;
    (void)view;
    (void)shownImageAvailable;
    BOOL productionLoad =
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            associationValueForView:view
            kind:MFPlatformQuickReplyHookAssociationKindQQAvatarProductionLoad] != nil;
    MFQQInventoryRefreshDecision decision =
        MFQQInventoryRefreshDecisionMake(productionLoad ?
            MFQQInventoryEventProductionAvatarLoad :
            MFQQInventoryEventNaturalAvatarLoad);
    if (decision.scheduleFullReplacement) {
        [self scheduleUnreadDiagnosticForSource:@"avatar-list-event"];
    }
}

- (void)hookCoordinator:(id)coordinator
    willObserveDouyinSelectionWithController:(id)controller
                                    tableView:(id)tableView
                                    indexPath:(id)indexPath
                                   fromAvatar:(BOOL)fromAvatar {
    (void)coordinator;
    (void)fromAvatar;
    [self.douyinAdapter observeDouyinSelectionWithController:controller
                                     tableView:tableView
                                     indexPath:indexPath];
}

- (void)hookCoordinator:(id)coordinator
    didObserveDouyinListDidUpdate:(id)controller {
    (void)coordinator;
    [self.douyinAdapter observeDouyinListDidUpdate:controller];
}

- (void)hookCoordinator:(id)coordinator
    didObserveDouyinChatsDidUpdate:(id)manager
                             source:(NSString *)source {
    (void)coordinator;
    [self.douyinAdapter observeDouyinChatsDidUpdate:manager source:source];
}

- (void)hookCoordinator:(id)coordinator
    didObserveDouyinDidLoadAllWithManager:(id)manager
                              dataSource:(id)dataSource
                           conversations:(id)conversations {
    (void)coordinator;
    MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-native-load-completed managerPresent=%d dataSourcePresent=%d conversationsPresent=%d observerOnly=1 identityLogged=0 contentCaptured=0", manager != nil, dataSource != nil, conversations != nil);
    [self.douyinAdapter observeDouyinChatsDidUpdate:manager source:@"did-load-all"];
}

- (uint64_t)hookCoordinator:(id)coordinator
    willObserveQQGroupRemoteNotificationWithIsInGroupAssistant:
        (BOOL)isInGroupAssistant
        groupCode:(id)groupCode
              type:(uint64_t)routeType
     jumpGroupGuild:(BOOL)jumpGroupGuild
       bodyContent:(id)bodyContent
           userInfo:(id)userInfo {
    (void)coordinator;
    return [self observeQQGroupRemoteNotificationInvocationWithIsInGroupAssistant:
        isInGroupAssistant groupCode:groupCode type:routeType
        jumpGroupGuild:jumpGroupGuild bodyContent:bodyContent userInfo:userInfo];
}

- (void)registerQQUnreadListenerIfPossible {
    if (self.qqAdapter.qqDiagnosticRecentListenerRegistered ||
        ![self.platformIdentifier isEqualToString:@"qq"]) {
        return;
    }
    MFQQDisplayCapabilityRegistry *capabilities =
        self.qqAdapter.qqDisplayCapabilities ?:
            [MFQQDisplayCapabilityRegistry resolveCurrentRuntime];
    self.qqAdapter.qqDisplayCapabilities = capabilities;
    if (!capabilities.listEventsReady) {
        return;
    }
    Class wrapperClass = NSClassFromString(MFObservedQQKernelWrapperClass);
    SEL wrapperSelector = NSSelectorFromString(
        @"currentActiveWrapperSession");
    id wrapper = MFQQDisplayInvokeClassObjectGetter(
        wrapperClass, wrapperSelector,
        [capabilities implementationForCapability:
            MFQQDisplayCapabilityCurrentWrapperSession]);
    Class wrapperSessionClass = NSClassFromString(
        MFObservedQQWrapperSessionClass);
    SEL serviceSelector = NSSelectorFromString(@"getRecentContactService");
    id service = MFQQDisplayInvokeObjectGetter(
        wrapper, wrapperSessionClass, serviceSelector,
        [capabilities implementationForCapability:
            MFQQDisplayCapabilityRecentContactService]);
    Class serviceClass = NSClassFromString(MFObservedQQRecentServiceClass);
    SEL addSelector = NSSelectorFromString(
        @"addKernelRecentContactListener:");
    IMP addImplementation = [capabilities implementationForCapability:
        MFQQDisplayCapabilityAddRecentContactListener];
    BOOL serviceExact = [service isKindOfClass:serviceClass];
    BOOL addContract = serviceExact &&
        MFQQDisplayDispatchMatches(service, addSelector, addImplementation);
    Class listenerClass = MFObservedQQDiagnosticListenerClass();
    BOOL registered = NO;
    if (addContract && listenerClass != Nil) {
        id listener = [listenerClass new];
        @try {
            uint64_t token = ((uint64_t (*)(id, SEL, id))(void *)
                addImplementation)(service,
                    addSelector, listener);
            self.qqAdapter.qqDiagnosticRecentService = service;
            self.qqAdapter.qqDiagnosticRecentListener = listener;
            self.qqAdapter.qqDiagnosticRecentListenerToken = token;
            self.qqAdapter.qqDiagnosticRecentListenerRegistered = YES;
            registered = YES;
        } @catch (__unused NSException *exception) {
            registered = NO;
        }
    }
    NSLog(@"[MeiFlow] platform-quick-reply-unread event=qq-listener-registration serviceExact=%d addContract=%d registered=%d tokenPresent=%d syncListInvoked=0 identityLogged=0 contentCaptured=0",
          serviceExact,
          addContract,
          registered,
          self.qqAdapter.qqDiagnosticRecentListenerToken != 0);
}

- (void)runQQChatIdentityDiagnosticProbe {
    NSAssert(NSThread.isMainThread,
             @"QQ chat identity diagnostic runs on the main thread.");
    if (self.platform != MFQuickReplyPlatformQQ ||
        self.qqAdapter.qqChatIdentityDiagnosticProbeConsumed) {
        return;
    }
    self.qqAdapter.qqChatIdentityDiagnosticProbeConsumed = YES;
    UIViewController *listController = self.latestQQRecentController;
    UINavigationController *navigation = listController.navigationController;
    UIViewController *currentController = navigation.topViewController;
    NSString *currentControllerClass =
        NSStringFromClass(currentController.class);
    BOOL currentChatVisible = listController != nil && navigation != nil &&
        currentController != nil &&
        ([currentControllerClass
            isEqualToString:@"C2CAIOChatViewController"] ||
         [currentControllerClass
            hasSuffix:@".C2CAIOChatViewController"]) &&
        currentController.viewIfLoaded.window != nil &&
        navigation.topViewController == currentController;
    Class controllerOwner = NSClassFromString(MFObservedQQControllerOwner);
    BOOL controllerOwnerAvailable = controllerOwner != Nil;
    SEL contextSelector = NSSelectorFromString(@"getAIOChatContext");
    MFObservedDynamicMethodEvidence contextEvidence =
        MFObservedCollectDynamicMethodEvidence(
            controllerOwner, contextSelector, "@16@0:8", 2, @"QQ");
    BOOL currentControllerKindOfOwner = currentController != nil &&
        controllerOwnerAvailable &&
        [currentController isKindOfClass:controllerOwner];
    id context = nil;
    if (currentChatVisible && currentControllerKindOfOwner &&
        contextEvidence.dynamicContractReady) {
        @try {
            context = ((id (*)(id, SEL))(void *)
                contextEvidence.implementation)(currentController,
                                                contextSelector);
        } @catch (__unused NSException *exception) {
            context = nil;
        }
    }
    BOOL contextPresent = context != nil;
    Class contextExpectedClass =
        NSClassFromString(MFObservedQQContextClass);
    BOOL contextExpectedClassAvailable = contextExpectedClass != Nil;
    BOOL contextExactClass = contextPresent &&
        contextExpectedClassAvailable &&
        object_getClass(context) == contextExpectedClass;
    BOOL contextKindOfExpectedClass = contextPresent &&
        contextExpectedClassAvailable &&
        [context isKindOfClass:contextExpectedClass];

    SEL peerUIDSelector = NSSelectorFromString(@"peerUid");
    MFObservedDynamicMethodEvidence peerUIDEvidence =
        MFObservedCollectDynamicMethodEvidence(
            contextExpectedClass, peerUIDSelector, "@16@0:8", 2,
            @"QQ");
    NSString *peerUID = nil;
    if (contextKindOfExpectedClass &&
        peerUIDEvidence.dynamicContractReady) {
        @try {
            peerUID = MFQuickReplyStringFromValue(
                ((id (*)(id, SEL))(void *)peerUIDEvidence.implementation)(
                    context, peerUIDSelector));
        } @catch (__unused NSException *exception) {
            peerUID = nil;
        }
    }
    BOOL peerUIDPresent = peerUID.length > 0;
    BOOL peerUIDComponentValid =
        MFQuickReplyIdentityComponentIsValid(peerUID, 8);

    SEL peerUINSelector = NSSelectorFromString(@"peerUin");
    MFObservedDynamicMethodEvidence peerUINEvidence =
        MFObservedCollectDynamicMethodEvidence(
            contextExpectedClass, peerUINSelector, "@16@0:8", 2,
            @"QQ");
    NSString *peerUIN = nil;
    if (contextKindOfExpectedClass &&
        peerUINEvidence.dynamicContractReady) {
        @try {
            peerUIN = MFQuickReplyStringFromValue(
                ((id (*)(id, SEL))(void *)peerUINEvidence.implementation)(
                    context, peerUINSelector));
        } @catch (__unused NSException *exception) {
            peerUIN = nil;
        }
    }
    BOOL peerUINPresent = peerUIN.length > 0;
    BOOL peerUINComponentValid =
        MFQuickReplyIdentityComponentIsValid(peerUIN, 8);

    SEL chatTypeSelector = NSSelectorFromString(@"chatType");
    MFObservedDynamicMethodEvidence chatTypeEvidence =
        MFObservedCollectDynamicMethodEvidence(
            contextExpectedClass, chatTypeSelector, "i16@0:8", 2,
            @"QQ");
    int chatType = -1;
    BOOL chatTypeKnown = NO;
    if (contextKindOfExpectedClass &&
        chatTypeEvidence.dynamicContractReady) {
        @try {
            chatType = ((int (*)(id, SEL))(void *)
                chatTypeEvidence.implementation)(context,
                                                 chatTypeSelector);
            chatTypeKnown = YES;
        } @catch (__unused NSException *exception) {
            chatType = -1;
        }
    }
    BOOL chatTypeNonnegative = chatTypeKnown && chatType >= 0;
    BOOL dynamicIdentityWouldBuild = currentChatVisible &&
        contextKindOfExpectedClass && peerUIDComponentValid &&
        peerUINComponentValid && chatTypeNonnegative;
    MFVerboseLog(@"[MeiFlow] qq-chat-identity-diagnostic event=dynamic-contract-diagnostic segment=context currentChatVisible=%d controllerOwnerAvailable=%d currentControllerKindOfOwner=%d contextMethodPresent=%d contextDirectOwnerMatches=%d contextTypeMatches=%d contextArgumentCountMatches=%d contextImageMatches=%d contextLegacyOffsetMatches=%d contextDynamicContractReady=%d contextPresent=%d contextExpectedClassAvailable=%d contextExactClass=%d contextKindOfExpectedClass=%d main=%d oneShot=1 observerOnly=1 systemActionExecuted=0 listSelectionInvoked=0 rootResetInvoked=0 identityLogged=0",
          currentChatVisible, controllerOwnerAvailable,
          currentControllerKindOfOwner, contextEvidence.methodPresent,
          contextEvidence.directOwnerMatches, contextEvidence.typeMatches,
          contextEvidence.argumentCountMatches,
          contextEvidence.imageMatches,
          NO,
          contextEvidence.dynamicContractReady, contextPresent,
          contextExpectedClassAvailable, contextExactClass,
          contextKindOfExpectedClass, NSThread.isMainThread);
    MFVerboseLog(@"[MeiFlow] qq-chat-identity-diagnostic event=dynamic-contract-diagnostic segment=peer peerUIDMethodPresent=%d peerUIDDirectOwnerMatches=%d peerUIDTypeMatches=%d peerUIDArgumentCountMatches=%d peerUIDImageMatches=%d peerUIDLegacyOffsetMatches=%d peerUIDDynamicContractReady=%d peerUIDPresent=%d peerUIDComponentValid=%d peerUINMethodPresent=%d peerUINDirectOwnerMatches=%d peerUINTypeMatches=%d peerUINArgumentCountMatches=%d peerUINImageMatches=%d peerUINLegacyOffsetMatches=%d peerUINDynamicContractReady=%d peerUINPresent=%d peerUINComponentValid=%d main=%d oneShot=1 observerOnly=1 systemActionExecuted=0 listSelectionInvoked=0 rootResetInvoked=0 identityLogged=0",
          peerUIDEvidence.methodPresent,
          peerUIDEvidence.directOwnerMatches,
          peerUIDEvidence.typeMatches,
          peerUIDEvidence.argumentCountMatches,
          peerUIDEvidence.imageMatches,
          NO,
          peerUIDEvidence.dynamicContractReady,
          peerUIDPresent, peerUIDComponentValid,
          peerUINEvidence.methodPresent,
          peerUINEvidence.directOwnerMatches,
          peerUINEvidence.typeMatches,
          peerUINEvidence.argumentCountMatches,
          peerUINEvidence.imageMatches,
          NO,
          peerUINEvidence.dynamicContractReady,
          peerUINPresent, peerUINComponentValid, NSThread.isMainThread);
    MFVerboseLog(@"[MeiFlow] qq-chat-identity-diagnostic event=dynamic-contract-diagnostic segment=chat chatTypeMethodPresent=%d chatTypeDirectOwnerMatches=%d chatTypeTypeMatches=%d chatTypeArgumentCountMatches=%d chatTypeImageMatches=%d chatTypeLegacyOffsetMatches=%d chatTypeDynamicContractReady=%d chatTypeKnown=%d chatTypeNonnegative=%d dynamicIdentityWouldBuild=%d main=%d oneShot=1 observerOnly=1 systemActionExecuted=0 listSelectionInvoked=0 rootResetInvoked=0 identityLogged=0",
          chatTypeEvidence.methodPresent,
          chatTypeEvidence.directOwnerMatches,
          chatTypeEvidence.typeMatches,
          chatTypeEvidence.argumentCountMatches,
          chatTypeEvidence.imageMatches,
          NO,
          chatTypeEvidence.dynamicContractReady,
          chatTypeKnown, chatTypeNonnegative,
          dynamicIdentityWouldBuild, NSThread.isMainThread);
}

+ (instancetype)sharedRuntime {
    static MFPlatformQuickReplyRuntime *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFPlatformQuickReplyRuntime new];
    });
    return probe;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _processGeneration = NSUUID.UUID.UUIDString;
        // The adapters own the platform state (audit D6, second step); they
        // read the process generation above.
        _qqAdapter = [[MFQQQuickReplyAdapter alloc] initWithRuntime:self];
        _douyinAdapter = [[MFDouyinQuickReplyAdapter alloc] initWithRuntime:self];
        _sessionsByIdentity = [NSMutableDictionary dictionary];
        _sessionsByHandle = [NSMutableDictionary dictionary];
        _recordIDsByServerHandle = @{};
        _avatarTasks = [NSMutableDictionary dictionary];
        _nativeAvatarCaptureViews = [NSMutableDictionary dictionary];
        _avatarLoadQueue = [NSMutableArray array];
        _queuedAvatarIdentities = [NSMutableSet set];
        _activeQQAvatarIdentities = [NSMutableSet set];
        _lastCompletedLiveDisplayItems = @[];
        _lastDouyinInventoryStructure = @[];
        NSURLSessionConfiguration *configuration =
            [NSURLSessionConfiguration defaultSessionConfiguration];
        configuration.requestCachePolicy =
            NSURLRequestReturnCacheDataElseLoad;
        configuration.timeoutIntervalForRequest = 10.0;
        configuration.timeoutIntervalForResource = 15.0;
        configuration.HTTPMaximumConnectionsPerHost =
            MFObservedMaximumConcurrentAvatarLoads;
        _avatarSession = [NSURLSession
            sessionWithConfiguration:configuration];
    }
    return self;
}

- (uint64_t)observeQQGroupRemoteNotificationInvocationWithIsInGroupAssistant:
        (BOOL)isInGroupAssistant
    groupCode:(id)groupCode
          type:(uint64_t)routeType
 jumpGroupGuild:(BOOL)jumpGroupGuild
   bodyContent:(id)bodyContent
       userInfo:(id)userInfo {
    self.qqAdapter.qqGroupNotificationParameterSequence += 1;
    uint64_t sequence = self.qqAdapter.qqGroupNotificationParameterSequence;
    NSString *normalizedGroupCode = MFQuickReplyStringFromValue(groupCode);
    NSUInteger liveGroupCandidateCount = 0;
    NSUInteger liveGroupMatchCount = 0;
    BOOL currentInventoryMatch = NO;
    for (MFPlatformQuickReplySession *session in
            self.sessionsByIdentity.allValues) {
        BOOL currentGroup = session.qqDisplayInventoryRevision ==
                self.qqAdapter.qqDisplayInventoryRevision &&
            session.qqAvatarBindingKnown &&
            session.qqAvatarChatType == 2 &&
            session.qqAvatarPeerUIN.length > 0;
        if (!currentGroup) {
            continue;
        }
        liveGroupCandidateCount += 1;
        if (normalizedGroupCode.length > 0 &&
            [session.qqAvatarPeerUIN
                isEqualToString:normalizedGroupCode]) {
            liveGroupMatchCount += 1;
            currentInventoryMatch = YES;
        }
    }
    BOOL uniqueLiveGroupMatch = liveGroupMatchCount == 1;
    MFVerboseLog(@"[MeiFlow] qq-group-notification-parameter event=invoked sequence=%llu isInGroupAssistant=%d groupCodePresent=%d groupCodeClass=%@ groupCodeNormalized=%d type=%llu jumpGroupGuild=%d bodyContentPresent=%d bodyContentClass=%@ userInfoPresent=%d userInfoClass=%@ liveGroupCandidateCount=%lu liveGroupMatchCount=%lu uniqueLiveGroupMatch=%d currentInventoryMatch=%d main=%d groupCodeValueLogged=0 identityLogged=0 payloadLogged=0 selectorInvokedByProbe=0 navigationMutated=0",
          (unsigned long long)sequence, isInGroupAssistant,
          groupCode != nil,
          groupCode == nil ? @"" : NSStringFromClass([groupCode class]),
          normalizedGroupCode.length > 0,
          (unsigned long long)routeType, jumpGroupGuild,
          bodyContent != nil,
          bodyContent == nil ? @"" :
              NSStringFromClass([bodyContent class]),
          userInfo != nil,
          userInfo == nil ? @"" : NSStringFromClass([userInfo class]),
          (unsigned long)liveGroupCandidateCount,
          (unsigned long)liveGroupMatchCount,
          uniqueLiveGroupMatch, currentInventoryMatch,
          NSThread.isMainThread);
    return sequence;
}

- (void)scheduleQQRemoteNotificationRouteProbeInstallation {
    if (self.platform != MFQuickReplyPlatformQQ) {
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [[MFQQRemoteNotificationRoute sharedProbe]
            installIfPossible];
    });
}

- (void)installQQGroupRemoteNotificationParameterProbeIfPossible {
    [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
        ensureQQGroupRemoteNotificationParameterProbeIfPossible];
    return;

}

- (void)start {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self start]; });
        return;
    }
    NSString *bundleIdentifier = nil;
    MFQuickReplyPlatform platform = MFQuickReplyPlatformUnknown;
    if (self.started || !MFPlatformRuntimeHostMatches(
            &bundleIdentifier, &platform)) {
        return;
    }
    self.bundleIdentifier = bundleIdentifier;
    self.platform = platform;
    self.platformIdentifier = MFQuickReplyPlatformIdentifier(platform);
    if (platform == MFQuickReplyPlatformQQ) {
        // QQ 收付款 has no public URL: the More panel runs QQ's own quick
        // action in the window.
        [MFAppShortcutPerformer installForBundleIdentifier:bundleIdentifier];
        NSError *pseudonymError = nil;
        // The record QQ has written since 225: qq-pseudonym-material-v1.bin.
        self.qqAdapter.qqPseudonymKeyMaterial = [MFQuickReplyPseudonymKeyMaterial
            loadOrCreateNamedInCurrentContainer:@"qq" magic:@"MFQQKEY1"
                                          error:&pseudonymError];
        NSLog(@"[MeiFlow] qq-pseudonym event=key-ready ready=%d keyLengthValid=%d keyIDValid=%d reason=%ld keyValueLogged=0 keyIDLogged=0 identityLogged=0",
              self.qqAdapter.qqPseudonymKeyMaterial != nil,
              self.qqAdapter.qqPseudonymKeyMaterial.key.length == 32,
              [[NSUUID alloc] initWithUUIDString:
                    self.qqAdapter.qqPseudonymKeyMaterial.keyID] != nil,
              (long)pseudonymError.code);
        NSURL *sharedDirectoryURL =
            MFNotificationIdentityAppGroupDirectoryURL(MFQuickReplyPlatformQQ);
        NSError *mirrorError = nil;
        BOOL mirrorReady = self.qqAdapter.qqPseudonymKeyMaterial != nil &&
            sharedDirectoryURL != nil &&
            MFMirrorNotificationIdentityMaterial(
                MFQuickReplyPlatformQQ,
                self.qqAdapter.qqPseudonymKeyMaterial.key,
                self.qqAdapter.qqPseudonymKeyMaterial.keyID,
                sharedDirectoryURL,
                &mirrorError);
        NSLog(@"[MeiFlow] qq-notification-identity event=shared-key-mirror ready=%d groupContainerReady=%d sourceKeyReady=%d reason=%ld mainQQSoleWriter=1 extensionReadOnly=1 keyLogged=0 keyIDLogged=0 pathLogged=0",
              mirrorReady,
              sharedDirectoryURL != nil,
              self.qqAdapter.qqPseudonymKeyMaterial != nil,
              (long)mirrorError.code);
    }
    if (platform == MFQuickReplyPlatformDouyin) {
        // Douyin's pseudonym key stays in its own container (425).
        NSError *keyError = nil;
        self.douyinAdapter.douyinPseudonymKeyMaterial = [MFQuickReplyPseudonymKeyMaterial
            loadOrCreateNamedInCurrentContainer:@"douyin" magic:@"MFPSKEY1"
                                          error:&keyError];
        NSLog(@"[MeiFlow] douyin-pseudonym event=key-ready ready=%d reason=%ld keyValueLogged=0 keyIDLogged=0 identityLogged=0",
              self.douyinAdapter.douyinPseudonymKeyMaterial != nil, (long)keyError.code);
        [self.douyinAdapter restoreDouyinInventoryCache];
    }
    self.started = YES;
    __weak typeof(self) weakSelf = self;
    BOOL transportStarted = [MFPlatformQuickReplyTransport
        startClientWithProcessGeneration:self.processGeneration
        commandHandler:^(NSString *opaqueHandle,
                         MFPlatformQuickReplyClientAcknowledgement ack) {
            [weakSelf activateOpaqueHandle:opaqueHandle completion:ack];
        }];
    if (!transportStarted) {
        self.started = NO;
        return;
    }
    [MFPlatformQuickReplyTransport observeClientConnectionChangesForObserver:self
        selector:@selector(clientConnectionDidChange:)
        foregroundNotificationName:UIApplicationDidBecomeActiveNotification];
    // 2026-11-25 audit B39: a Dock host attached in SpringBoard; the inventory
    // that was held back while nobody could see it goes out now.
    __weak typeof(self) weakDemandSelf = self;
    MFQuickReplyDockDemandObserve(self.platform, ^{
        typeof(self) demandSelf = weakDemandSelf;
        if (demandSelf.liveDisplayDeferredUntilDockDemand &&
            MFQuickReplyDockDemandIsActive(demandSelf.platform)) {
            [demandSelf publishSessions];
        }
    });
    BOOL notificationIdentityHandlerReady =
        self.platform == MFQuickReplyPlatformQQ ?
            [self.qqAdapter installQQNotificationIdentityHandler] :
        self.platform == MFQuickReplyPlatformDouyin ?
            [self.douyinAdapter installDouyinNotificationIdentityHandler] : YES;
    [NSNotificationCenter.defaultCenter
        addObserver:self
           selector:@selector(cancelAvatarLoadsForBackground:)
               name:UIApplicationDidEnterBackgroundNotification
             object:nil];
    [NSNotificationCenter.defaultCenter
        addObserver:self
           selector:@selector(publishHeldBackInventoryForBackground:)
               name:UIApplicationDidEnterBackgroundNotification
             object:nil];
    [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
        startForPlatform:self.platform
        bundleIdentifier:self.bundleIdentifier
        processGeneration:self.processGeneration
        sink:self];
    [self installHooksAttempt:0];
    [self installQQGroupRemoteNotificationParameterProbeIfPossible];
    [self scheduleQQRemoteNotificationRouteProbeInstallation];
    [[MFPlatformConversationABIDiagnosticProbe sharedProbe]
        startPassiveForPlatform:self.platform];
    if ([self.platformIdentifier isEqualToString:@"douyin"]) {
        [self.douyinAdapter scheduleDouyinGlobalBootstrapAttempt:0];
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=started platform=%@ bundle=%@ generationReady=1 processIdentity=1 notificationIdentityHandlerReady=%d capabilityDiscovery=started versionRead=0 identityLogged=0",
          self.platformIdentifier, self.bundleIdentifier,
          notificationIdentityHandlerReady);
}

- (void)installHooksAttempt:(NSUInteger)attempt {
    if (!self.started || attempt > 8) {
        return;
    }
    // Transitional forwarding boundary: Coordinator owns all hook slots.
    [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
        installHooksAttempt:attempt];
    return;
}

// Responsibility slices remain in this translation unit so cached private
// IMPs, diagnostic offsets, hook predecessors, and call order stay unchanged.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"
#include "MFQuickReplyUnreadPipeline.inc"
#include "MFQuickReplyAvatarPipeline.inc"
#include "MFQuickReplyLivePublication.inc"
- (void)invalidateQQLiveDisplayInventory {
    self.qqAdapter.qqDisplayInventoryRevision += 1;
    self.qqAdapter.qqLiveInventoryAvailable = NO;
    [self.sessionsByHandle removeAllObjects];
    self.recordIDsByServerHandle = @{};
    [self publishQQLiveDisplaySessions];
}

- (void)publishQQLiveDisplaySessions {
    if (self.qqAdapter.qqPseudonymKeyMaterial.key.length != 32 ||
        [[NSUUID alloc] initWithUUIDString:
            self.qqAdapter.qqPseudonymKeyMaterial.keyID] == nil) {
        NSLog(@"[MeiFlow] qq-live-display event=publish-rejected reason=pseudonym-key-unavailable keyValueLogged=0 keyIDLogged=0 identityLogged=0 avatarBytesLogged=0");
        return;
    }
    if (self.publishInFlight) {
        self.publishPending = YES;
        return;
    }
    NSArray<MFPlatformQuickReplySession *> *sessions =
        [self.sessionsByIdentity.allValues
            sortedArrayUsingComparator:^NSComparisonResult(
                MFPlatformQuickReplySession *left,
                MFPlatformQuickReplySession *right) {
            if (left.nativeOrder < right.nativeOrder) {
                return NSOrderedAscending;
            }
            if (left.nativeOrder > right.nativeOrder) {
                return NSOrderedDescending;
            }
            return [left.clientRecordID compare:right.clientRecordID];
        }];
    NSMutableArray<NSDictionary<NSString *, id> *> *items =
        [NSMutableArray array];
    NSMutableDictionary<NSString *, MFPlatformQuickReplySession *> *
        submittedSessions = [NSMutableDictionary dictionary];
    UINavigationController *selectedNavigation =
        self.latestQQRecentController.navigationController;
    UIViewController *selectedNavigationTop =
        selectedNavigation.topViewController;
    UITabBarController *selectedTab = selectedNavigation.tabBarController;
    BOOL messagesTabSelected = selectedTab != nil &&
        selectedTab.selectedViewController != nil &&
        MFObservedControllerContainsDescendant(
            selectedTab.selectedViewController, selectedNavigation);
    BOOL selectedSurfaceVisible = messagesTabSelected &&
        MFObservedQQChatControllerIsCurrentVisible(selectedNavigationTop);
    NSString *selectedPeerUIN = nil;
    int selectedChatType = -1;
    BOOL selectedChatTypeSupported = NO;
    BOOL selectedRouteKeyReady = selectedSurfaceVisible &&
        MFObservedQQControllerRouteValues(selectedNavigationTop, NULL,
            &selectedPeerUIN, &selectedChatType) &&
        MFQQDockChatTypeIsSupported(selectedChatType) &&
        selectedPeerUIN.length > 0;
    selectedChatTypeSupported = MFQQDockChatTypeIsSupported(selectedChatType);
    BOOL c2cRouteCapabilityReady =
        MFObservedQQCommonUtilRouteContract(NULL, NULL, NULL);
    BOOL groupRouteCapabilityReady =
        MFObservedQQGroupProductionRouteContract(NULL, NULL, NULL);
    BOOL dataLineRouteCapabilityReady =
        MFObservedQQDataLineRouteContract(NULL, NULL, NULL);
    BOOL routeCapabilityReady = c2cRouteCapabilityReady ||
        groupRouteCapabilityReady || dataLineRouteCapabilityReady;
    uint32_t ordinal = 0;
    NSUInteger activationAvailableCount = 0;
    NSUInteger c2cActivationAvailableCount = 0;
    NSUInteger groupActivationAvailableCount = 0;
    for (MFPlatformQuickReplySession *session in sessions) {
        if (session.qqDisplayInventoryRevision !=
                self.qqAdapter.qqDisplayInventoryRevision ||
            !session.nativeOrderKnown ||
            session.avatarData.length > MFQuickReplyAvatarByteLimit ||
            session.clientRecordID.length != 36) {
            continue;
        }
        if (session.stableSessionPseudonym.length != 32) {
            continue;
        }
        BOOL selected = selectedRouteKeyReady &&
            session.qqAvatarChatType == selectedChatType &&
            [session.qqAvatarPeerUIN isEqualToString:selectedPeerUIN];
        BOOL c2cActivationAvailable = c2cRouteCapabilityReady &&
            session.qqAvatarChatType == 1;
        BOOL groupActivationAvailable = groupRouteCapabilityReady &&
            session.qqAvatarChatType == 2;
        BOOL dataLineActivationAvailable = dataLineRouteCapabilityReady &&
            session.qqAvatarChatType == MFQQDataLineChatType;
        BOOL activationAvailable = session.qqAvatarBindingKnown &&
            session.qqAvatarPeerUIN.length > 0 &&
            (c2cActivationAvailable || groupActivationAvailable ||
             dataLineActivationAvailable);
        activationAvailableCount += activationAvailable;
        c2cActivationAvailableCount += activationAvailable &&
            c2cActivationAvailable;
        groupActivationAvailableCount += activationAvailable &&
            groupActivationAvailable;
        [items addObject:@{
            @"clientRecordID": session.clientRecordID,
            @"stableSessionPseudonym": session.stableSessionPseudonym,
            @"ordinal": @(ordinal++),
            @"avatarData": session.avatarIsPlaceholder ? [NSData data] :
                (session.avatarData ?: [NSData data]),
            @"nickname": session.nickname ?: @"",
            @"selected": @(selected),
            @"hasUnread": session.unreadStateKnown && session.hasUnread ?
                @YES : @NO,
            @"activationAvailable": @(activationAvailable)
        }];
        submittedSessions[session.clientRecordID] = session;
    }
    BOOL inventoryAvailable = self.qqAdapter.qqLiveInventoryAvailable &&
        (sessions.count == 0 || items.count > 0);
    if (!inventoryAvailable) {
        [items removeAllObjects];
        [submittedSessions removeAllObjects];
        [self.sessionsByHandle removeAllObjects];
        self.recordIDsByServerHandle = @{};
    }
    uint64_t inventoryRevision = self.qqAdapter.qqDisplayInventoryRevision;
    NSString *pseudonymKeyID = [self.qqAdapter.qqPseudonymKeyMaterial.keyID copy];
    NSUInteger submittedItemCount = items.count;
    __weak typeof(self) weakSelf = self;
    [self submitLiveDisplayItems:items
                        sessions:submittedSessions
                  pseudonymKeyID:pseudonymKeyID
              inventoryAvailable:inventoryAvailable
                    stillCurrent:^BOOL {
        return [weakSelf.qqAdapter.qqPseudonymKeyMaterial.keyID isEqualToString:pseudonymKeyID] &&
            weakSelf.qqAdapter.qqDisplayInventoryRevision == inventoryRevision;
    }
             sessionStillCurrent:^BOOL(MFPlatformQuickReplySession *session) {
        return session.qqDisplayInventoryRevision == inventoryRevision;
    }
                       onCurrent:nil
                         settled:^(uint64_t revision, NSUInteger mappingCount,
                                   BOOL accepted, BOOL current, NSString *reason) {
        MFVerboseLog(@"[MeiFlow] qq-live-display event=publish-completed revision=%llu items=%lu mappings=%lu accepted=%d current=%d reason=%@ routeCapabilityReady=%d c2cRouteCapabilityReady=%d groupRouteCapabilityReady=%d activationAvailableCount=%lu c2cActivationAvailableCount=%lu groupActivationAvailableCount=%lu selectedChatTypeSupported=%d identityLogged=0 avatarBytesLogged=0",
              (unsigned long long)revision,
              (unsigned long)submittedItemCount,
              (unsigned long)mappingCount, accepted, current,
              reason, routeCapabilityReady,
              c2cRouteCapabilityReady,
              groupRouteCapabilityReady,
              (unsigned long)activationAvailableCount,
              (unsigned long)c2cActivationAvailableCount,
              (unsigned long)groupActivationAvailableCount,
              selectedChatTypeSupported);
    }];
}

- (void)clientConnectionDidChange:(NSNotification *)notification {
    if ([notification.userInfo[@"initialConnection"] boolValue] && self.publishInFlight) return;
    self.clientConnectionRevision += 1;
    self.liveDisplayHasCompletedPublication = NO;
    [self.sessionsByHandle removeAllObjects];
    self.recordIDsByServerHandle = @{};
    for (MFPlatformQuickReplySession *session in self.sessionsByIdentity.allValues) session.opaqueHandle = nil;
    [self publishSessions];
}

// Douyin's own container; the restore / save in +Live.inc go through here.
- (NSURL *)douyinInventoryCacheDirectory {
    return MFDouyinInventoryCacheDefaultDirectory();
}

// QQ and Douyin are the only platforms this runtime serves; both publish the
// pseudonymous live inventory. The legacy plaintext record path is gone (429).
- (void)publishSessions {
    if (self.platform == MFQuickReplyPlatformQQ) {
        [self publishQQLiveDisplaySessions];
    } else if (self.platform == MFQuickReplyPlatformDouyin) {
        [self.douyinAdapter publishDouyinLiveDisplaySessions];
    }
}

// The inventory held back while the user was in the App goes out as the App
// leaves the foreground, so SpringBoard holds it before any Dock opens.
- (void)publishHeldBackInventoryForBackground:(__unused NSNotification *)notification {
    if (self.liveDisplayDeferredUntilDockDemand) {
        [self publishSessions];
    }
}

#include "MFQuickReplyActivationPipeline.inc"
#pragma clang diagnostic pop
@end
