#import "../Shared/MFQuickReplyVisibleSurface.h"
#import "../../Runtime/MFVerboseLogging.h"
#import "../../Runtime/MFConstants.h"
#import "MFWeChatLiveDisplayProducer.h"

#import "../Shared/MFPlatformQuickReplyTransport.h"
#import "../Shared/MFNotificationIdentityChallenge.h"
#import "../Shared/MFQuickReplyPlatform.h"
#import "MFWeChatAvatarProvider.h"
#import "MFWeChatDisplayCapabilityRegistry.h"
#import "MFWeChatLiveDisplayItemBuilder.h"
#import "MFWeChatNicknameProvider.h"
#import "MFWeChatNotificationIdentityActivationPolicy.h"
#import "../Shared/MFNotificationIdentityMaterial.h"
#import "MFWeChatIdentityReader.h"
#import "MFWeChatSourceRelativeRoutePolicy.h"
#import "MFWeChatSourceRelativeRouter.h"
#import "MFWeChatSessionInventory.h"
#import "MFWeChatStableSessionPseudonym.h"
#import "../Shared/MFQuickReplyPseudonymKeyMaterial.h"

#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <string.h>

static const NSTimeInterval MFWeChatTransientInventoryRetentionSeconds = 3.0;

static NSString *MFWeChatNotificationIdentityEmptyReason(
    BOOL producerAvailable,
    BOOL publicationInFlight,
    BOOL publicationConfirmed,
    BOOL publicationInventoryAvailable
) {
    if (!producerAvailable) return @"not-ready";
    return publicationInFlight ||
        (publicationConfirmed && publicationInventoryAvailable) ?
        @"not-found" : @"not-ready";
}

static BOOL MFWeChatDisplayProjectionReady(
    NSUInteger invalidCandidateCount,
    NSUInteger avatarUnavailableCount,
    BOOL projectionSubmittedOrConfirmed
) {
    return invalidCandidateCount == 0 && avatarUnavailableCount == 0 &&
        projectionSubmittedOrConfirmed;
}

static NSDictionary<NSString *, id> *MFWeChatLiveContactsByHandle(
    NSArray<NSDictionary<NSString *, NSString *> *> *mappings,
    NSDictionary<NSString *, id> *contactsByRecordID
) {
    if (mappings.count != contactsByRecordID.count) return nil;
    NSMutableDictionary<NSString *, id> *contactsByHandle =
        [NSMutableDictionary dictionaryWithCapacity:mappings.count];
    NSMutableSet<NSString *> *seenRecordIDs = [NSMutableSet set];
    for (NSDictionary<NSString *, NSString *> *mapping in mappings) {
        NSString *recordID = mapping[@"clientRecordID"];
        NSString *handle = mapping[@"opaqueHandle"];
        id contact = contactsByRecordID[recordID];
        if (recordID.length != 36 || handle.length != 36 ||
            contact == nil || [seenRecordIDs containsObject:recordID] ||
            contactsByHandle[handle] != nil) return nil;
        [seenRecordIDs addObject:recordID];
        contactsByHandle[handle] = contact;
    }
    return [contactsByHandle copy];
}

@interface MFWeChatLiveDisplayProducer ()
@property (nonatomic, copy, readwrite) NSString *processGeneration;
@property (nonatomic, strong) MFWeChatLiveDisplayItemBuilder *itemBuilder;
@property (nonatomic, strong) MFWeChatAvatarProviderCache *avatarCache;
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL publishInFlight;
@property (nonatomic, assign) BOOL publishPending;
@property (nonatomic, assign) BOOL pendingInventoryAvailable;
@property (nonatomic, assign) BOOL inventoryAvailable;
@property (nonatomic, assign) BOOL lastPublishedInventoryAvailable;
@property (nonatomic, assign) BOOL lastPublicationConfirmed;
@property (nonatomic, assign) uint64_t inventoryEpoch;
@property (nonatomic, copy)
    NSArray<NSDictionary<NSString *, id> *> *pendingInventoryCandidates;
@property (nonatomic, strong, nullable)
    MFWeChatDisplayCapabilityRegistry *pendingCapabilities;
@property (nonatomic, strong, nullable) id pendingRouteManagerProxy;
@property (nonatomic, assign) uint64_t revision;
@property (nonatomic, copy)
    NSArray<NSDictionary<NSString *, id> *> *lastPublishedItems;
@property (nonatomic, copy)
    NSArray<NSDictionary<NSString *, NSString *> *> *lastPublishedMappings;
@property (nonatomic, strong, nullable) id routeManagerProxy;
@property (nonatomic, copy) NSDictionary<NSString *, id> *contactsByHandle;
@property (nonatomic, copy)
    NSArray<NSDictionary<NSString *, id> *> *notificationIdentityRecords;
@property (nonatomic, copy, nullable) NSData *notificationIdentityKey;
@property (nonatomic, copy, nullable) NSString *notificationIdentityKeyID;
@property (nonatomic, assign) BOOL notificationIdentityMaterialReady;
@property (nonatomic, copy, nullable) NSString *currentVisibleInternalUsername;
@property (nonatomic, copy) NSString *desiredSelectionToken;
// nil is unknown; @"" is a confirmed empty selection.
@property (nonatomic, copy, nullable) NSString *appliedSelectionToken;
@property (nonatomic, assign) BOOL selectionInFlight;
@property (nonatomic, copy) NSString *selectionRetryToken;
@property (nonatomic, assign) NSUInteger selectionRetryCount;
@property (nonatomic, assign) NSUInteger selectionRetryGeneration;
@property (nonatomic, assign) BOOL selectionRetryScheduled;
@property (nonatomic, assign) BOOL transientInventoryRetentionScheduled;
- (BOOL)publishInventoryCandidates:(NSArray<NSDictionary<NSString *, id> *> *)candidates
    capabilities:(nullable MFWeChatDisplayCapabilityRegistry *)capabilities
    routeManagerProxy:(nullable id)routeManagerProxy
    inventoryAvailable:(BOOL)inventoryAvailable;
- (void)drainSelectionDelta;
- (void)scheduleSelectionDeltaRetry;
- (void)drainPendingInventory;
@end

static UIViewController *MFWeChatLiveCurrentVisibleController(void) {
    return MFQuickReplyCurrentVisibleController();
}

static NSString *MFWeChatLiveUsernameForVisibleChat(
    UIViewController *controller,
    BOOL *contactContractExactOut
) {
    if (contactContractExactOut != NULL) {
        *contactContractExactOut = NO;
    }
    return MFWeChatIdentityUsernameForChatController(
        controller, contactContractExactOut);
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
    // WeChat's own disk scan empties the key directory in its container
    // (device, 2026-11-19); the next start then made a new key and SpringBoard
    // dropped the pinned and blacklisted sessions bound to the old one. The
    // record also stays in WeChat's standard defaults, and the app-group
    // mirror of the same key is the last source before a new key.
    NSError *error = nil;
    NSURL *mirrorDirectory =
        MFNotificationIdentityAppGroupDirectoryURL(MFQuickReplyPlatformWeChat);
    MFNotificationIdentityKeyMaterial *mirror = mirrorDirectory == nil ? nil :
        MFLoadNotificationIdentityMaterialReadOnly(
            MFQuickReplyPlatformWeChat, mirrorDirectory, NULL);
    MFQuickReplyPseudonymKeyMaterial *material = [MFQuickReplyPseudonymKeyMaterial
        loadOrCreateNamedInCurrentContainer:@"wechat" magic:@"MFWXKEY1"
                         copyInUserDefaults:NSUserDefaults.standardUserDefaults
                                defaultsKey:@"com.xcode.meiflow.quickreply.wechat.pseudonym-material-v1"
                                   recovery:mirror == nil ? nil :
            [MFQuickReplyPseudonymKeyMaterial materialWithKey:mirror.key keyID:mirror.keyID]
                                      error:&error];
    NSLog(@"[MeiFlow] wechat-pseudonym-material event=loaded origin=%@ ready=%d identityLogged=0 contentCaptured=0",
          material.origin ?: @"none", material != nil);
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
        MFNotificationIdentityAppGroupDirectoryURL(MFQuickReplyPlatformWeChat);
    NSError *notificationMaterialError = nil;
    BOOL notificationMaterialReady =
        notificationMaterialDirectory != nil &&
        MFMirrorNotificationIdentityMaterial(
            MFQuickReplyPlatformWeChat,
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
        [MFPlatformQuickReplyTransport observeClientConnectionChangesForObserver:self
            selector:@selector(clientConnectionDidChange:)
            foregroundNotificationName:UIApplicationDidBecomeActiveNotification];
        [MFPlatformQuickReplyTransport
            setClientNotificationIdentityHandler:^(
                NSData *challengeKey,
                NSArray<NSData *> *candidateTokens,
                MFPlatformQuickReplyClientNotificationIdentityCompletion
                    completion) {
                typeof(self) strongSelf = weakSelf;
                if (strongSelf == nil ||
                    strongSelf.notificationIdentityRecords.count == 0) {
                    completion(nil, MFWeChatNotificationIdentityEmptyReason(
                        strongSelf != nil,
                        strongSelf.publishInFlight,
                        strongSelf.lastPublicationConfirmed,
                        strongSelf.lastPublishedInventoryAvailable));
                    return;
                }
                NSString *reason = nil;
                NSString *recordID =
                    MFNotificationIdentityResolveUniqueClientRecordID(
                        challengeKey, candidateTokens,
                        strongSelf.notificationIdentityRecords,
                        MF_NS(MF_BUNDLE_ID_WECHAT), &reason);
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

- (BOOL)publishInventoryCandidates:
        (NSArray<NSDictionary<NSString *, id> *> *)candidates
                         capabilities:
        (MFWeChatDisplayCapabilityRegistry *)capabilities
                    routeManagerProxy:(id)routeManagerProxy {
    return [self publishInventoryCandidates:candidates capabilities:capabilities
        routeManagerProxy:routeManagerProxy inventoryAvailable:YES];
}

- (void)invalidateInventory {
    [self publishInventoryCandidates:@[] capabilities:nil
        routeManagerProxy:nil inventoryAvailable:NO];
}

- (BOOL)publishInventoryCandidates:
        (NSArray<NSDictionary<NSString *, id> *> *)candidates
                         capabilities:(MFWeChatDisplayCapabilityRegistry *)capabilities
                    routeManagerProxy:(id)routeManagerProxy
                   inventoryAvailable:(BOOL)inventoryAvailable {
    NSParameterAssert(NSThread.isMainThread);
    if (!self.started) {
        return NO;
    }
    if (inventoryAvailable &&
        (![candidates isKindOfClass:NSArray.class] || !capabilities.inventoryReady)) {
        [self invalidateInventory];
        return NO;
    }
    self.inventoryEpoch += 1;
    self.inventoryAvailable = inventoryAvailable;
    if (!inventoryAvailable) {
        self.contactsByHandle = @{};
        self.notificationIdentityRecords = @[];
        self.routeManagerProxy = nil;
        self.desiredSelectionToken = @"";
    }
    if (self.publishInFlight) {
        self.contactsByHandle = @{};
        self.notificationIdentityRecords = @[];
        self.publishPending = YES;
        self.pendingInventoryCandidates = [candidates copy];
        self.pendingInventoryAvailable = inventoryAvailable;
        self.pendingCapabilities = capabilities;
        self.pendingRouteManagerProxy = routeManagerProxy;
        return NO;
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
            username.length == 0 || !booleansValid ||
            [activeAvatarCacheKeys containsObject:username]) {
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
        NSData *avatarData = avatar.avatarAccepted ? avatar.avatarData : nil;
        if (avatarData.length == 0) {
            avatarUnavailable += 1;
        } else {
            avatarCacheHit += avatar.cacheHit ? 1 : 0;
            avatarEncoded += avatar.cacheHit ? 0 : 1;
        }
        // Asset readiness does not own native membership or notification routing.
        // Empty bytes are explicit metadata-only membership, never a fake image.
        MFWeChatNicknameProviderResult *nickname =
            MFWeChatCopyConversationNicknameUsingImplementation(
                contact, nicknameImplementation);
        NSString *nicknameValue = nickname.nicknameAccepted ?
            nickname.nickname : @"";
        nicknameUnavailable += nickname.nicknameAccepted ? 0 : 1;
        [values addObject:@{
            @"internalUsername": username,
            @"nickname": nicknameValue,
            @"avatarData": avatarData ?: [NSData data],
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
    if (inventoryAvailable && invalidCandidates > 0) {
        BOOL retainedConfirmedSnapshot = self.lastPublicationConfirmed &&
            self.lastPublishedInventoryAvailable;
        self.inventoryAvailable = NO;
        self.contactsByHandle = @{};
        self.notificationIdentityRecords = @[];
        self.routeManagerProxy = nil;
        self.desiredSelectionToken = @"";
        if (retainedConfirmedSnapshot) {
            uint64_t retentionEpoch = self.inventoryEpoch;
            if (!self.transientInventoryRetentionScheduled) {
                self.transientInventoryRetentionScheduled = YES;
                __weak typeof(self) weakSelf = self;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                    (int64_t)(MFWeChatTransientInventoryRetentionSeconds * NSEC_PER_SEC)),
                    dispatch_get_main_queue(), ^{
                    typeof(self) strongSelf = weakSelf;
                    if (strongSelf == nil) return;
                    strongSelf.transientInventoryRetentionScheduled = NO;
                    if (strongSelf.inventoryEpoch == retentionEpoch &&
                        !strongSelf.inventoryAvailable) {
                        [strongSelf invalidateInventory];
                    }
                });
            }
            MFVerboseLog(@"[MeiFlow] wechat-live-display event=transient-unready invalid=%lu retainedConfirmedSnapshot=1 retentionSeconds=%.1f inventoryEpoch=%llu activationAvailable=0 identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
                  (unsigned long)invalidCandidates,
                  MFWeChatTransientInventoryRetentionSeconds,
                  (unsigned long long)retentionEpoch);
            return MFWeChatDisplayProjectionReady(
                invalidCandidates, avatarUnavailable, NO);
        }
        [self invalidateInventory];
        return MFWeChatDisplayProjectionReady(
            invalidCandidates, avatarUnavailable, NO);
    }
    NSArray<NSDictionary<NSString *, id> *> *items = inventoryAvailable ?
        [self.itemBuilder buildItemsFromValues:values
            currentNativeSessionKeys:activeAvatarCacheKeys.allObjects] : @[];
    if (items == nil || (inventoryAvailable && candidates.count > 0 && items.count == 0)) {
        // Nonempty native membership must serialize at least one item, including
        // metadata-only members. An empty projection here is not authoritative.
        [self invalidateInventory];
        return NO;
    }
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
                MFNotificationPseudonymCandidateString(
                    MFQuickReplyPlatformWeChat,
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
    if (self.lastPublicationConfirmed &&
        inventoryAvailable == self.lastPublishedInventoryAvailable &&
        (!inventoryAvailable || self.contactsByHandle.count == items.count) &&
        [items isEqualToArray:self.lastPublishedItems]) {
        NSDictionary<NSString *, id> *currentContactsByHandle =
            MFWeChatLiveContactsByHandle(self.lastPublishedMappings, contactsByRecordID);
        if (currentContactsByHandle != nil) {
            // UI equality does not preserve native object/manager identity.
            self.contactsByHandle = currentContactsByHandle;
            self.routeManagerProxy = routeReady ? routeManagerProxy : nil;
            self.notificationIdentityRecords = [identityRecords copy];
            MFVerboseLog(@"[MeiFlow] wechat-live-display event=unchanged incoming=%lu ready=%lu avatarUnavailable=%lu nicknameUnavailable=%lu invalid=%lu routeReady=%d avatarCacheHit=%lu avatarCacheExactImageHit=%lu avatarCacheSharedCGImageHit=%lu avatarCacheSourceReleased=%lu avatarCacheCGImageChanged=%lu avatarCacheColdMiss=%lu avatarCacheInvalid=%lu avatarEncoded=%lu avatarCacheEvicted=%lu processingMs=%ld nativeBindingsRefreshed=1 identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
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
            return MFWeChatDisplayProjectionReady(
                invalidCandidates, avatarUnavailable, YES);
        }
    }
    // The last accepted handle and identity maps stay usable while this
    // publication is in flight: SpringBoard keeps each record's handle, so a
    // pull-down racing a new message still resolves and opens its chat.
    self.publishInFlight = YES;
    // Until the current completion installs its mappings, the old local cache
    // cannot prove which publication the server most recently accepted.
    self.lastPublicationConfirmed = NO;
    self.revision += 1;
    uint64_t revision = self.revision;
    uint64_t inventoryEpoch = self.inventoryEpoch;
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
        inventoryAvailable:inventoryAvailable
        completion:^(BOOL accepted,
                     NSArray<NSDictionary<NSString *, NSString *> *> *mappings,
                     NSString *reasonCode) {
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil) {
            return;
        }
        BOOL ownsFlight = strongSelf.revision == revision;
        NSDictionary<NSString *, id> *nextContactsByHandle =
            MFWeChatLiveContactsByHandle(mappings, capturedContactsByRecordID);
        BOOL current = accepted && ownsFlight &&
            strongSelf.inventoryEpoch == inventoryEpoch &&
            mappings.count == items.count && nextContactsByHandle != nil;
        if (ownsFlight) {
            strongSelf.publishInFlight = NO;
        }
        if (current) {
            strongSelf.lastPublishedItems = items;
            strongSelf.lastPublishedMappings = [mappings copy];
            strongSelf.lastPublishedInventoryAvailable = inventoryAvailable;
            strongSelf.lastPublicationConfirmed = YES;
            strongSelf.contactsByHandle = nextContactsByHandle;
            strongSelf.routeManagerProxy = capturedRouteManagerProxy;
            strongSelf.appliedSelectionToken = capturedSelectionToken;
            strongSelf.notificationIdentityRecords =
                capturedIdentityRecords;
        } else if (accepted && nextContactsByHandle != nil &&
                   strongSelf.inventoryEpoch == inventoryEpoch) {
            // SpringBoard applied this publication even though a newer
            // inventory is already queued: its handles are what SpringBoard
            // will send, and these contacts are still the same chats.
            strongSelf.contactsByHandle = nextContactsByHandle;
            if (capturedRouteManagerProxy != nil) {
                strongSelf.routeManagerProxy = capturedRouteManagerProxy;
            }
            strongSelf.notificationIdentityRecords = capturedIdentityRecords;
        }
        MFVerboseLog(@"[MeiFlow] wechat-live-display event=publish-completed revision=%llu accepted=%d current=%d items=%lu mappings=%lu routeReady=%d reason=%@ identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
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
    MFVerboseLog(@"[MeiFlow] wechat-live-display event=inventory incoming=%lu ready=%lu avatarUnavailable=%lu nicknameUnavailable=%lu invalid=%lu revision=%llu submitted=%d routeReady=%d avatarCacheHit=%lu avatarCacheExactImageHit=%lu avatarCacheSharedCGImageHit=%lu avatarCacheSourceReleased=%lu avatarCacheCGImageChanged=%lu avatarCacheColdMiss=%lu avatarCacheInvalid=%lu avatarEncoded=%lu avatarCacheEvicted=%lu processingMs=%ld identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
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
    return MFWeChatDisplayProjectionReady(
        invalidCandidates, avatarUnavailable, submitted);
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
    BOOL inventoryAvailable = self.pendingInventoryAvailable;
    self.publishPending = NO;
    self.pendingInventoryCandidates = @[];
    self.pendingCapabilities = nil;
    self.pendingRouteManagerProxy = nil;
    if (candidates != nil) {
        [self publishInventoryCandidates:candidates
                            capabilities:capabilities
                       routeManagerProxy:routeManagerProxy
                      inventoryAvailable:inventoryAvailable];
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
    MFVerboseLog(@"[MeiFlow] wechat-live-selection event=surface-observed decision=%lu currentVisible=%d chat=%d contactContract=%d mapped=%d controllerClass=%@ usernameLogged=0 recordIDLogged=0 identityLogged=0 contentCaptured=0",
          (unsigned long)decision, currentVisible, isChat,
          contactContractExact, recordID.length == 36,
          appearing == nil ? @"" : NSStringFromClass(appearing.class));
    [self drainSelectionDelta];
}

- (void)clientConnectionDidChange:(NSNotification *)notification {
    if ([notification.userInfo[@"initialConnection"] boolValue] && self.publishInFlight) return;
    self.inventoryEpoch += 1;
    self.inventoryAvailable = NO;
    self.publishPending = NO;
    self.pendingInventoryCandidates = @[];
    self.pendingCapabilities = nil;
    self.pendingRouteManagerProxy = nil;
    self.lastPublicationConfirmed = NO;
    self.lastPublishedMappings = @[];
    self.contactsByHandle = @{};
    self.notificationIdentityRecords = @[];
    self.appliedSelectionToken = nil;
    self.selectionRetryGeneration += 1;
    self.selectionRetryScheduled = NO;
    [[MFWeChatSessionInventory sharedProbe]
        requestRefreshForReason:@"transport-connection-changed"];
}

- (void)drainSelectionDelta {
    NSParameterAssert(NSThread.isMainThread);
    NSString *desiredToken = self.desiredSelectionToken ?: @"";
    if (![self.selectionRetryToken isEqualToString:desiredToken]) {
        self.selectionRetryToken = desiredToken;
        self.selectionRetryCount = 0;
        self.selectionRetryGeneration += 1;
        self.selectionRetryScheduled = NO;
    }
    if (!self.started || !self.inventoryAvailable ||
        self.publishInFlight || self.selectionInFlight ||
        self.itemBuilder == nil || self.lastPublishedItems.count == 0 ||
        [self.desiredSelectionToken
            isEqualToString:self.appliedSelectionToken]) {
        return;
    }
    NSString *capturedToken = [self.desiredSelectionToken copy] ?: @"";
    self.selectionInFlight = YES;
    uint64_t inventoryEpoch = self.inventoryEpoch;
    uint64_t publicationRevision = self.revision;
    NSString *previousAppliedToken = self.appliedSelectionToken;
    BOOL publicationWasConfirmed = self.lastPublicationConfirmed;
    // The server may apply this delta even if its reply never reaches us.
    // Neither the old token nor full-snapshot dedup may claim it is confirmed.
    self.appliedSelectionToken = nil;
    self.lastPublicationConfirmed = NO;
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
        if (accepted && strongSelf.inventoryAvailable &&
            strongSelf.inventoryEpoch == inventoryEpoch &&
            strongSelf.revision == publicationRevision) {
            strongSelf.lastPublicationConfirmed = publicationWasConfirmed;
            strongSelf.selectionRetryCount = 0;
            strongSelf.selectionRetryGeneration += 1;
            strongSelf.selectionRetryScheduled = NO;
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
        MFVerboseLog(@"[MeiFlow] wechat-live-selection event=delta-completed accepted=%d clear=%d superseded=%d reason=%@ recordIDLogged=0 identityLogged=0 avatarBytesLogged=0",
              accepted, capturedToken.length == 0, superseded,
              reasonCode ?: @"");
        if (superseded) {
            [strongSelf drainSelectionDelta];
        } else if (!accepted || strongSelf.inventoryEpoch != inventoryEpoch) {
            [strongSelf scheduleSelectionDeltaRetry];
        }
    }];
    if (!submitted) {
        self.selectionInFlight = NO;
        // A rejected local submission never left the process.
        self.appliedSelectionToken = previousAppliedToken;
        self.lastPublicationConfirmed = publicationWasConfirmed;
        [self scheduleSelectionDeltaRetry];
    }
    MFVerboseLog(@"[MeiFlow] wechat-live-selection event=delta-submitted submitted=%d clear=%d fullSnapshotRepublished=0 avatarBytesSent=0 recordIDLogged=0 identityLogged=0",
          submitted, capturedToken.length == 0);
}


- (void)scheduleSelectionDeltaRetry {
    if (!self.started || !self.inventoryAvailable ||
        self.selectionRetryScheduled || self.selectionRetryCount >= 2) return;
    self.selectionRetryCount += 1;
    self.selectionRetryScheduled = YES;
    NSUInteger generation = self.selectionRetryGeneration;
    uint64_t inventoryEpoch = self.inventoryEpoch;
    uint64_t revision = self.revision;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(0.2 * self.selectionRetryCount * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf.selectionRetryGeneration != generation) return;
        strongSelf.selectionRetryScheduled = NO;
        if (strongSelf.inventoryEpoch != inventoryEpoch ||
            strongSelf.revision != revision) return;
        // Read the latest desired selection. Inventory invalidation and newer
        // publications make this retry obsolete; a newer surface resets it.
        [strongSelf drainSelectionDelta];
    });
}

@end
