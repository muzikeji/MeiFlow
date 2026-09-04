#import "MFWeChatLiveDisplayProducer.h"

#import "MFPlatformQuickReplyTransport.h"
#import "MFNotificationIdentityChallenge.h"
#import "MFQuickReplyPlatform.h"
#import "MFWeChatAvatarProvider.h"
#import "MFWeChatDisplayCapabilityRegistry.h"
#import "MFWeChatLiveDisplayItemBuilder.h"
#import "MFWeChatNicknameProvider.h"
#import "MFWeChatNotificationIdentityActivationPolicy.h"
#import "MFWeChatNotificationIdentityMaterial.h"
#import "MFWeChatSourceRelativeRoutePolicy.h"
#import "MFWeChatSourceRelativeRouter.h"
#import "MFWeChatStableSessionPseudonym.h"

#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <string.h>

typedef id (*MFWeChatLiveObjectGetterIMP)(id, SEL);

@interface MFWeChatLiveDisplayProducer ()
@property (nonatomic, copy, readwrite) NSString *processGeneration;
@property (nonatomic, strong) MFWeChatLiveDisplayItemBuilder *itemBuilder;
@property (nonatomic, strong) MFWeChatAvatarProviderCache *avatarCache;
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL publishInFlight;
@property (nonatomic, assign) BOOL publishPending;
@property (nonatomic, copy)
    NSArray<NSDictionary<NSString *, id> *> *pendingInventoryCandidates;
@property (nonatomic, strong, nullable)
    MFWeChatDisplayCapabilityRegistry *pendingCapabilities;
@property (nonatomic, strong, nullable) id pendingRouteManagerProxy;
@property (nonatomic, assign) uint64_t revision;
@property (nonatomic, copy)
    NSArray<NSDictionary<NSString *, id> *> *lastPublishedItems;
@property (nonatomic, strong, nullable) id routeManagerProxy;
@property (nonatomic, copy) NSDictionary<NSString *, id> *contactsByHandle;
@property (nonatomic, copy)
    NSArray<NSDictionary<NSString *, id> *> *notificationIdentityRecords;
@property (nonatomic, copy, nullable) NSData *notificationIdentityKey;
@property (nonatomic, copy, nullable) NSString *notificationIdentityKeyID;
@property (nonatomic, assign) BOOL notificationIdentityMaterialReady;
@property (nonatomic, copy, nullable) NSString *currentVisibleInternalUsername;
@property (nonatomic, copy) NSString *desiredSelectionToken;
@property (nonatomic, copy) NSString *appliedSelectionToken;
@property (nonatomic, assign) BOOL selectionInFlight;
- (void)drainSelectionDelta;
- (void)drainPendingInventory;
@end

static BOOL MFWeChatLiveGetterSignatureMatches(id receiver,
                                                NSString *selectorName) {
    NSMethodSignature *signature = nil;
    @try {
        signature = [receiver methodSignatureForSelector:
            NSSelectorFromString(selectorName)];
    } @catch (__unused NSException *exception) {
        return NO;
    }
    return signature != nil && signature.numberOfArguments == 2 &&
        strcmp(signature.methodReturnType, "@") == 0 &&
        strcmp([signature getArgumentTypeAtIndex:0], "@") == 0 &&
        strcmp([signature getArgumentTypeAtIndex:1], ":") == 0;
}

static UIViewController *MFWeChatLiveCurrentVisibleController(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            scene.activationState != UISceneActivationStateForegroundActive) {
            continue;
        }
        UIWindow *candidateWindow = nil;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (!window.hidden && window.alpha > 0.01 &&
                window.windowLevel == UIWindowLevelNormal &&
                window.rootViewController != nil &&
                (candidateWindow == nil || window.isKeyWindow)) {
                candidateWindow = window;
            }
        }
        UIViewController *controller = candidateWindow.rootViewController;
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

static NSString *MFWeChatLiveUsernameForVisibleChat(
    UIViewController *controller,
    BOOL *contactContractExactOut
) {
    if (contactContractExactOut != NULL) {
        *contactContractExactOut = NO;
    }
    Class chatClass = NSClassFromString(@"BaseMsgContentViewController");
    if (chatClass == Nil || controller == nil ||
        ![controller isKindOfClass:chatClass] ||
        !MFWeChatLiveGetterSignatureMatches(controller, @"GetContact")) {
        return nil;
    }
    id contact = nil;
    @try {
        MFWeChatLiveObjectGetterIMP getter =
            (MFWeChatLiveObjectGetterIMP)(void *)objc_msgSend;
        contact = getter(controller, NSSelectorFromString(@"GetContact"));
    } @catch (__unused NSException *exception) {
        return nil;
    }
    Class contactClass = NSClassFromString(@"CContact");
    BOOL contactExact = contactClass != Nil && contact != nil &&
        [contact isKindOfClass:contactClass] &&
        MFWeChatLiveGetterSignatureMatches(contact, @"m_nsUsrName");
    if (contactContractExactOut != NULL) {
        *contactContractExactOut = contactExact;
    }
    if (!contactExact) {
        return nil;
    }
    id value = nil;
    @try {
        MFWeChatLiveObjectGetterIMP getter =
            (MFWeChatLiveObjectGetterIMP)(void *)objc_msgSend;
        value = getter(contact, NSSelectorFromString(@"m_nsUsrName"));
    } @catch (__unused NSException *exception) {
        return nil;
    }
    if (![value isKindOfClass:NSString.class]) {
        return nil;
    }
    NSString *username = value;
    BOOL valid = username.length > 0 && username.length <= 256 &&
        [username lengthOfBytesUsingEncoding:NSUTF8StringEncoding] <= 512 &&
        [username rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location == NSNotFound;
    return valid ? username : nil;
}

@implementation MFWeChatLiveDisplayProducer

+ (instancetype)sharedProducer {
    static MFWeChatLiveDisplayProducer *producer;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        producer = [MFWeChatLiveDisplayProducer new];
        producer.processGeneration = NSUUID.UUID.UUIDString;
        producer.avatarCache = [MFWeChatAvatarProviderCache new];
        producer.lastPublishedItems = @[];
        producer.contactsByHandle = @{};
        producer.pendingInventoryCandidates = @[];
        producer.notificationIdentityRecords = @[];
        producer.desiredSelectionToken = @"";
        producer.appliedSelectionToken = @"";
    });
    return producer;
}

- (BOOL)start {
    if (!NSThread.isMainThread || self.started ||
        !MFQuickReplyCurrentProcessMatchesPlatform(
            MFQuickReplyPlatformWeChat)) {
        return self.started;
    }
    NSError *error = nil;
    MFWeChatPseudonymKeyMaterial *material =
        [MFWeChatPseudonymKeyMaterial
            loadOrCreateForCurrentWeChatContainer:&error];
    if (material == nil || error != nil) {
        NSLog(@"[MeiFlow] wechat-live-display event=start-rejected reason=key-material errorCode=%ld identityLogged=0",
              (long)error.code);
        return NO;
    }
    self.itemBuilder = [[MFWeChatLiveDisplayItemBuilder alloc]
        initWithProcessGeneration:self.processGeneration
                             key:material.key
                           keyID:material.keyID];
    if (self.itemBuilder == nil) {
        return NO;
    }
    NSURL *notificationMaterialDirectory =
        MFWeChatNotificationIdentityAppGroupDirectoryURL();
    NSError *notificationMaterialError = nil;
    BOOL notificationMaterialReady =
        notificationMaterialDirectory != nil &&
        MFWeChatMirrorNotificationIdentityMaterial(
            material.key, material.keyID,
            notificationMaterialDirectory,
            &notificationMaterialError);
    self.notificationIdentityMaterialReady = notificationMaterialReady;
    self.notificationIdentityKey = notificationMaterialReady ?
        material.key : nil;
    self.notificationIdentityKeyID = notificationMaterialReady ?
        material.keyID : nil;
    NSLog(@"[MeiFlow] wechat-notification-identity event=shared-key-mirror ready=%d groupContainerReady=%d sourceKeyReady=1 errorCode=%ld mainWeChatSoleWriter=1 extensionReadOnly=1 keyLogged=0 keyIDLogged=0 pathLogged=0",
          notificationMaterialReady,
          notificationMaterialDirectory != nil,
          (long)notificationMaterialError.code);
    __weak typeof(self) weakSelf = self;
    BOOL transportStarted = [MFPlatformQuickReplyTransport
        startClientWithProcessGeneration:self.processGeneration
        commandHandler:^(NSString *opaqueHandle,
                         MFPlatformQuickReplyClientAcknowledgement ack) {
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil) {
            ack(NO, @"not-ready");
            return;
        }
        id targetContact = strongSelf.contactsByHandle[opaqueHandle];
        id managerProxy = strongSelf.routeManagerProxy;
        if (targetContact == nil || managerProxy == nil) {
            ack(NO, targetContact == nil ? @"unknown-session" : @"not-ready");
            return;
        }
        [[MFWeChatSourceRelativeRouter sharedRouter]
            activateOpaqueHandle:opaqueHandle
            processGeneration:strongSelf.processGeneration
            contact:targetContact
            managerProxy:managerProxy
            completion:ack];
    }];
    self.started = transportStarted;
    if (transportStarted) {
        [MFPlatformQuickReplyTransport
            setClientNotificationIdentityHandler:^(
                NSData *challengeKey,
                NSArray<NSData *> *candidateTokens,
                MFPlatformQuickReplyClientNotificationIdentityCompletion
                    completion) {
                typeof(self) strongSelf = weakSelf;
                if (strongSelf == nil ||
                    strongSelf.notificationIdentityRecords.count == 0) {
                    completion(nil, @"not-ready");
                    return;
                }
                NSString *reason = nil;
                NSString *recordID =
                    MFNotificationIdentityResolveUniqueClientRecordID(
                        challengeKey, candidateTokens,
                        strongSelf.notificationIdentityRecords,
                        @"com.tencent.xin", &reason);
                MFWeChatNotificationIdentityActivationDecision *decision =
                    MFWeChatNotificationIdentityActivationPolicyDecision(
                        recordID, reason ?: @"not-ready");
                NSLog(@"[MeiFlow] wechat-notification-identity event=resolution-result currentRecords=%lu challengeTokens=%lu resolverMatched=%d activationAllowed=%d reason=%@ candidateValuesLogged=0 identityLogged=0 recordIDLogged=0 tokenLogged=0",
                      (unsigned long)
                          strongSelf.notificationIdentityRecords.count,
                      (unsigned long)candidateTokens.count,
                      decision.resolverMatched,
                      decision.activationAllowed,
                      decision.reasonCode);
                completion(decision.clientRecordID, decision.reasonCode);
            }];
        [self observeViewControllerDidAppear:
            MFWeChatLiveCurrentVisibleController()];
    }
    NSLog(@"[MeiFlow] wechat-live-display event=started transport=%d sourceRelativeRoute=1 liveSelectionDelta=1 versionRead=0 identityLogged=0",
          transportStarted);
    return transportStarted;
}

- (void)publishInventoryCandidates:
        (NSArray<NSDictionary<NSString *, id> *> *)candidates
                         capabilities:
        (MFWeChatDisplayCapabilityRegistry *)capabilities
                    routeManagerProxy:(id)routeManagerProxy {
    NSParameterAssert(NSThread.isMainThread);
    if (!self.started || ![candidates isKindOfClass:NSArray.class] ||
        !capabilities.inventoryReady) {
        return;
    }
    if (self.publishInFlight) {
        self.publishPending = YES;
        self.pendingInventoryCandidates = [candidates copy];
        self.pendingCapabilities = capabilities;
        self.pendingRouteManagerProxy = routeManagerProxy;
        return;
    }
    CFAbsoluteTime processingStartedAt = CFAbsoluteTimeGetCurrent();
    Class contactClass = NSClassFromString(@"CContact");
    IMP nicknameImplementation = [capabilities
        implementationForCapability:MFWeChatDisplayCapabilityNickname];
    IMP avatarImplementation = [capabilities
        implementationForCapability:MFWeChatDisplayCapabilityAvatar];
    BOOL routeReady = [[MFWeChatSourceRelativeRouter sharedRouter]
        isRouteReadyForManagerProxy:routeManagerProxy];
    NSMutableArray<NSDictionary<NSString *, id> *> *values =
        [NSMutableArray arrayWithCapacity:candidates.count];
    NSMutableDictionary<NSNumber *, id> *contactsByOrdinal =
        [NSMutableDictionary dictionaryWithCapacity:candidates.count];
    NSMutableDictionary<NSNumber *, NSString *> *usernamesByOrdinal =
        [NSMutableDictionary dictionaryWithCapacity:candidates.count];
    NSMutableSet<NSString *> *activeAvatarCacheKeys =
        [NSMutableSet setWithCapacity:candidates.count];
    NSUInteger avatarUnavailable = 0;
    NSUInteger avatarCacheHit = 0;
    NSUInteger avatarCacheExactImageHit = 0;
    NSUInteger avatarCacheSharedCGImageHit = 0;
    NSUInteger avatarCacheSourceReleased = 0;
    NSUInteger avatarCacheCGImageChanged = 0;
    NSUInteger avatarCacheColdMiss = 0;
    NSUInteger avatarCacheInvalid = 0;
    NSUInteger avatarEncoded = 0;
    NSUInteger nicknameUnavailable = 0;
    NSUInteger invalidCandidates = 0;
    for (NSUInteger index = 0; index < candidates.count; index += 1) {
        NSDictionary *candidate = [candidates[index]
            isKindOfClass:NSDictionary.class] ? candidates[index] : nil;
        id contact = candidate[@"contact"];
        NSString *username = [candidate[@"internalUsername"]
            isKindOfClass:NSString.class] ?
                candidate[@"internalUsername"] : @"";
        id hasUnreadValue = candidate[@"hasUnread"];
        id unreadKnownValue = candidate[@"unreadStateKnown"];
        BOOL booleansValid = hasUnreadValue != nil &&
            unreadKnownValue != nil &&
            CFGetTypeID((__bridge CFTypeRef)hasUnreadValue) ==
                CFBooleanGetTypeID() &&
            CFGetTypeID((__bridge CFTypeRef)unreadKnownValue) ==
                CFBooleanGetTypeID();
        if (candidate.count != 4 || contactClass == Nil || contact == nil ||
            contact == NSNull.null || object_getClass(contact) != contactClass ||
            username.length == 0 || !booleansValid) {
            invalidCandidates += 1;
            continue;
        }
        [activeAvatarCacheKeys addObject:username];
        MFWeChatAvatarProviderResult *avatar =
            [self.avatarCache
                avatarForConversationObject:contact
                admittedImplementation:avatarImplementation
                cacheKey:username];
        switch (avatar.cacheDecision) {
            case MFWeChatAvatarCacheDecisionHitExactImage:
                avatarCacheExactImageHit += 1;
                break;
            case MFWeChatAvatarCacheDecisionHitSharedCGImage:
                avatarCacheSharedCGImageHit += 1;
                break;
            case MFWeChatAvatarCacheDecisionMissSourceReleased:
                avatarCacheSourceReleased += 1;
                break;
            case MFWeChatAvatarCacheDecisionMissCGImageChanged:
                avatarCacheCGImageChanged += 1;
                break;
            case MFWeChatAvatarCacheDecisionMissNoEntry:
                avatarCacheColdMiss += 1;
                break;
            case MFWeChatAvatarCacheDecisionMissInvalidIdentity:
            case MFWeChatAvatarCacheDecisionMissInvalidData:
                avatarCacheInvalid += 1;
                break;
            case MFWeChatAvatarCacheDecisionUnknown:
                break;
        }
        if (!avatar.avatarAccepted || avatar.avatarData.length == 0) {
            avatarUnavailable += 1;
            continue;
        }
        avatarCacheHit += avatar.cacheHit ? 1 : 0;
        avatarEncoded += avatar.cacheHit ? 0 : 1;
        MFWeChatNicknameProviderResult *nickname =
            MFWeChatCopyConversationNicknameUsingImplementation(
                contact, nicknameImplementation);
        NSString *nicknameValue = nickname.nicknameAccepted ?
            nickname.nickname : @"";
        nicknameUnavailable += nickname.nicknameAccepted ? 0 : 1;
        [values addObject:@{
            @"internalUsername": username,
            @"nickname": nicknameValue,
            @"avatarData": avatar.avatarData,
            @"ordinal": @(index),
            @"selected": @([username isEqualToString:
                self.currentVisibleInternalUsername]),
            @"hasUnread": [unreadKnownValue boolValue] ?
                @([hasUnreadValue boolValue]) : @NO,
            @"activationAvailable": @(routeReady)
        }];
        contactsByOrdinal[@(index)] = contact;
        usernamesByOrdinal[@(index)] = username;
    }
    NSUInteger avatarCacheEvicted =
        [self.avatarCache retainOnlyCacheKeys:activeAvatarCacheKeys];
    NSArray<NSDictionary<NSString *, id> *> *items =
        [self.itemBuilder buildItemsFromValues:values];
    NSString *inventorySelectionToken = @"";
    for (NSDictionary<NSString *, id> *item in items) {
        if ([item[@"selected"] boolValue]) {
            inventorySelectionToken = item[@"clientRecordID"];
            break;
        }
    }
    self.desiredSelectionToken = inventorySelectionToken;
    NSMutableDictionary<NSString *, id> *contactsByRecordID =
        [NSMutableDictionary dictionaryWithCapacity:items.count];
    NSMutableArray<NSDictionary<NSString *, id> *> *identityRecords =
        [NSMutableArray arrayWithCapacity:items.count];
    for (NSDictionary<NSString *, id> *item in items) {
        NSString *recordID = item[@"clientRecordID"];
        id contact = contactsByOrdinal[item[@"ordinal"]];
        NSString *username = usernamesByOrdinal[item[@"ordinal"]];
        if (recordID.length == 36 && contact != nil && username.length > 0) {
            contactsByRecordID[recordID] = contact;
            NSMutableArray<NSString *> *identityCandidates =
                [NSMutableArray arrayWithObject:username];
            NSData *notificationPseudonym =
                self.notificationIdentityMaterialReady ?
                    MFWeChatNotificationUsernamePseudonym(
                        self.notificationIdentityKey, username) : nil;
            NSString *notificationCandidate =
                MFWeChatNotificationPseudonymCandidateString(
                    self.notificationIdentityKeyID,
                    notificationPseudonym);
            if (notificationCandidate.length > 0) {
                [identityCandidates addObject:notificationCandidate];
            }
            [identityRecords addObject:@{
                @"clientRecordID": recordID,
                @"identityCandidates": [identityCandidates copy]
            }];
        }
    }
    long processingElapsedMilliseconds = (long)(
        (CFAbsoluteTimeGetCurrent() - processingStartedAt) * 1000.0);
    if ([items isEqualToArray:self.lastPublishedItems]) {
        NSLog(@"[MeiFlow] wechat-live-display event=unchanged incoming=%lu ready=%lu avatarUnavailable=%lu nicknameUnavailable=%lu invalid=%lu routeReady=%d avatarCacheHit=%lu avatarCacheExactImageHit=%lu avatarCacheSharedCGImageHit=%lu avatarCacheSourceReleased=%lu avatarCacheCGImageChanged=%lu avatarCacheColdMiss=%lu avatarCacheInvalid=%lu avatarEncoded=%lu avatarCacheEvicted=%lu processingMs=%ld identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
              (unsigned long)candidates.count, (unsigned long)items.count,
              (unsigned long)avatarUnavailable,
              (unsigned long)nicknameUnavailable,
              (unsigned long)invalidCandidates, routeReady,
              (unsigned long)avatarCacheHit,
              (unsigned long)avatarCacheExactImageHit,
              (unsigned long)avatarCacheSharedCGImageHit,
              (unsigned long)avatarCacheSourceReleased,
              (unsigned long)avatarCacheCGImageChanged,
              (unsigned long)avatarCacheColdMiss,
              (unsigned long)avatarCacheInvalid,
              (unsigned long)avatarEncoded,
              (unsigned long)avatarCacheEvicted,
              processingElapsedMilliseconds);
        [self drainSelectionDelta];
        return;
    }
    self.publishInFlight = YES;
    self.revision += 1;
    uint64_t revision = self.revision;
    NSDictionary<NSString *, id> *capturedContactsByRecordID =
        [contactsByRecordID copy];
    NSArray<NSDictionary<NSString *, id> *> *capturedIdentityRecords =
        [identityRecords copy];
    NSString *capturedSelectionToken = [inventorySelectionToken copy];
    id capturedRouteManagerProxy = routeReady ? routeManagerProxy : nil;
    __weak typeof(self) weakSelf = self;
    BOOL submitted = [MFPlatformQuickReplyTransport
        publishLiveDisplayItems:items
        pseudonymKeyID:self.itemBuilder.pseudonymKeyID
        revision:revision
        completion:^(BOOL accepted,
                     NSArray<NSDictionary<NSString *, NSString *> *> *mappings,
                     NSString *reasonCode) {
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil) {
            return;
        }
        BOOL ownsFlight = strongSelf.revision == revision;
        BOOL current = accepted && ownsFlight &&
            mappings.count == items.count &&
            capturedContactsByRecordID.count == items.count;
        NSMutableDictionary<NSString *, id> *nextContactsByHandle =
            [NSMutableDictionary dictionaryWithCapacity:mappings.count];
        NSMutableSet<NSString *> *seenRecordIDs = [NSMutableSet set];
        for (NSDictionary<NSString *, NSString *> *mapping in mappings) {
            NSString *recordID = mapping[@"clientRecordID"];
            NSString *handle = mapping[@"opaqueHandle"];
            id contact = capturedContactsByRecordID[recordID];
            if (recordID.length != 36 || handle.length != 36 ||
                contact == nil || [seenRecordIDs containsObject:recordID] ||
                nextContactsByHandle[handle] != nil) {
                current = NO;
                break;
            }
            [seenRecordIDs addObject:recordID];
            nextContactsByHandle[handle] = contact;
        }
        if (ownsFlight) {
            strongSelf.publishInFlight = NO;
        }
        if (current) {
            strongSelf.lastPublishedItems = items;
            strongSelf.contactsByHandle = [nextContactsByHandle copy];
            strongSelf.routeManagerProxy = capturedRouteManagerProxy;
            strongSelf.appliedSelectionToken = capturedSelectionToken;
            strongSelf.notificationIdentityRecords =
                capturedIdentityRecords;
        }
        NSLog(@"[MeiFlow] wechat-live-display event=publish-completed revision=%llu accepted=%d current=%d items=%lu mappings=%lu routeReady=%d reason=%@ identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
              (unsigned long long)revision, accepted, current,
              (unsigned long)items.count, (unsigned long)mappings.count,
              routeReady, reasonCode ?: @"unknown");
        if (ownsFlight) {
            [strongSelf drainPendingInventory];
            [strongSelf drainSelectionDelta];
        }
    }];
    if (!submitted) {
        self.publishInFlight = NO;
        [self drainPendingInventory];
        [self drainSelectionDelta];
    }
    NSLog(@"[MeiFlow] wechat-live-display event=inventory incoming=%lu ready=%lu avatarUnavailable=%lu nicknameUnavailable=%lu invalid=%lu revision=%llu submitted=%d routeReady=%d avatarCacheHit=%lu avatarCacheExactImageHit=%lu avatarCacheSharedCGImageHit=%lu avatarCacheSourceReleased=%lu avatarCacheCGImageChanged=%lu avatarCacheColdMiss=%lu avatarCacheInvalid=%lu avatarEncoded=%lu avatarCacheEvicted=%lu processingMs=%ld identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
          (unsigned long)candidates.count, (unsigned long)items.count,
          (unsigned long)avatarUnavailable,
          (unsigned long)nicknameUnavailable,
          (unsigned long)invalidCandidates,
          (unsigned long long)revision, submitted, routeReady,
          (unsigned long)avatarCacheHit,
          (unsigned long)avatarCacheExactImageHit,
          (unsigned long)avatarCacheSharedCGImageHit,
          (unsigned long)avatarCacheSourceReleased,
          (unsigned long)avatarCacheCGImageChanged,
          (unsigned long)avatarCacheColdMiss,
          (unsigned long)avatarCacheInvalid,
          (unsigned long)avatarEncoded,
          (unsigned long)avatarCacheEvicted,
          processingElapsedMilliseconds);
}

- (void)drainPendingInventory {
    NSParameterAssert(NSThread.isMainThread);
    if (!self.started || self.publishInFlight || !self.publishPending) {
        return;
    }
    NSArray<NSDictionary<NSString *, id> *> *candidates =
        self.pendingInventoryCandidates;
    MFWeChatDisplayCapabilityRegistry *capabilities =
        self.pendingCapabilities;
    id routeManagerProxy = self.pendingRouteManagerProxy;
    self.publishPending = NO;
    self.pendingInventoryCandidates = @[];
    self.pendingCapabilities = nil;
    self.pendingRouteManagerProxy = nil;
    if (candidates != nil && capabilities.inventoryReady) {
        [self publishInventoryCandidates:candidates
                            capabilities:capabilities
                       routeManagerProxy:routeManagerProxy];
    }
}

- (void)observeViewControllerDidAppear:(id)controller {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self observeViewControllerDidAppear:controller];
        });
        return;
    }
    UIViewController *appearing =
        [controller isKindOfClass:UIViewController.class] ? controller : nil;
    BOOL currentVisible = appearing != nil &&
        MFWeChatLiveCurrentVisibleController() == appearing;
    Class chatClass = NSClassFromString(@"BaseMsgContentViewController");
    BOOL isChat = chatClass != Nil && appearing != nil &&
        [appearing isKindOfClass:chatClass];
    BOOL contactContractExact = NO;
    NSString *username = currentVisible && isChat ?
        MFWeChatLiveUsernameForVisibleChat(
            appearing, &contactContractExact) : nil;
    NSString *recordID = username.length > 0 ?
        [self.itemBuilder
            existingClientRecordIDForInternalUsername:username] : nil;
    MFWeChatVisibleSelectionInput input = {
        .main_thread = NSThread.isMainThread,
        .host_matched = MFQuickReplyCurrentProcessMatchesPlatform(
            MFQuickReplyPlatformWeChat),
        .controller_is_current_visible = currentVisible,
        .controller_is_chat = isChat,
        .contact_contract_exact = contactContractExact,
        .mapped_record_present = recordID.length == 36,
    };
    MFWeChatVisibleSelectionDecision decision =
        MFWeChatVisibleSelectionDecisionMake(input);
    if (decision == MFWeChatVisibleSelectionDecisionIgnore) {
        return;
    }
    self.currentVisibleInternalUsername =
        currentVisible && isChat && username.length > 0 ? username : nil;
    self.desiredSelectionToken =
        decision == MFWeChatVisibleSelectionDecisionSelect ? recordID : @"";
    NSLog(@"[MeiFlow] wechat-live-selection event=surface-observed decision=%lu currentVisible=%d chat=%d contactContract=%d mapped=%d controllerClass=%@ usernameLogged=0 recordIDLogged=0 identityLogged=0 contentCaptured=0",
          (unsigned long)decision, currentVisible, isChat,
          contactContractExact, recordID.length == 36,
          appearing == nil ? @"" : NSStringFromClass(appearing.class));
    [self drainSelectionDelta];
}

- (void)drainSelectionDelta {
    NSParameterAssert(NSThread.isMainThread);
    if (!self.started || self.publishInFlight || self.selectionInFlight ||
        self.itemBuilder == nil || self.lastPublishedItems.count == 0 ||
        [self.desiredSelectionToken
            isEqualToString:self.appliedSelectionToken]) {
        return;
    }
    NSString *capturedToken = [self.desiredSelectionToken copy] ?: @"";
    self.selectionInFlight = YES;
    __weak typeof(self) weakSelf = self;
    BOOL submitted = [MFPlatformQuickReplyTransport
        publishLiveSelectionForClientRecordID:
            capturedToken.length > 0 ? capturedToken : nil
        processGeneration:self.processGeneration
        completion:^(BOOL accepted, NSString *reasonCode) {
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil) {
            return;
        }
        strongSelf.selectionInFlight = NO;
        if (accepted) {
            strongSelf.appliedSelectionToken = capturedToken;
            NSMutableArray<NSDictionary<NSString *, id> *> *updatedItems =
                [NSMutableArray arrayWithCapacity:
                    strongSelf.lastPublishedItems.count];
            for (NSDictionary<NSString *, id> *item in
                    strongSelf.lastPublishedItems) {
                BOOL selected = capturedToken.length > 0 &&
                    [item[@"clientRecordID"]
                        isEqualToString:capturedToken];
                if ([item[@"selected"] boolValue] == selected) {
                    [updatedItems addObject:item];
                    continue;
                }
                NSMutableDictionary<NSString *, id> *updated =
                    [item mutableCopy];
                updated[@"selected"] = @(selected);
                [updatedItems addObject:[updated copy]];
            }
            strongSelf.lastPublishedItems = [updatedItems copy];
        }
        BOOL superseded = ![strongSelf.desiredSelectionToken
            isEqualToString:capturedToken];
        NSLog(@"[MeiFlow] wechat-live-selection event=delta-completed accepted=%d clear=%d superseded=%d reason=%@ recordIDLogged=0 identityLogged=0 avatarBytesLogged=0",
              accepted, capturedToken.length == 0, superseded,
              reasonCode ?: @"");
        if (superseded) {
            [strongSelf drainSelectionDelta];
        }
    }];
    if (!submitted) {
        self.selectionInFlight = NO;
    }
    NSLog(@"[MeiFlow] wechat-live-selection event=delta-submitted submitted=%d clear=%d fullSnapshotRepublished=0 avatarBytesSent=0 recordIDLogged=0 identityLogged=0",
          submitted, capturedToken.length == 0);
}

@end
