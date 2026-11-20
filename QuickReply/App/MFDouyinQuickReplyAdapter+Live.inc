// Douyin on the live display channel (425): the inventory leaves this process
// as keyed pseudonyms + nickname + avatar, held only in SpringBoard's memory;
// a notification is matched here against one-time challenge tokens. The raw
// identity ("douyin|<conversationID>|<shortID>") never leaves the process.

// conversationID and shortID of an in-process Douyin identity, or nil.
static NSArray<NSString *> *MFDouyinIdentityComponents(NSString *identity) {
    NSArray<NSString *> *parts = [identity componentsSeparatedByString:@"|"];
    return parts.count == 3 && [parts[0] isEqualToString:@"douyin"] &&
        parts[1].length > 0 && parts[2].length > 0 ?
            @[parts[1], parts[2]] : nil;
}

// Restored conversations sort after every natively loaded one until Douyin's
// own list places them.
static NSUInteger const MFDouyinCachedOrderBase = 1000000;

// Cold start (426): the conversations Douyin had last time, published before
// Douyin pages its own list in (it loads about 20 first). The native list
// updates each one as it loads; only an exhausted native list removes one.
- (void)restoreDouyinInventoryCache {
    MFQuickReplyPseudonymKeyMaterial *keyMaterial = self.douyinPseudonymKeyMaterial;
    NSURL *directory = [self.runtime douyinInventoryCacheDirectory];
    if (keyMaterial == nil || directory == nil) {
        return;
    }
    NSArray<NSDictionary<NSString *, id> *> *items =
        MFDouyinInventoryCacheLoad(directory, keyMaterial.keyID);
    NSUInteger restored = 0;
    for (NSDictionary<NSString *, id> *item in items) {
        NSString *identity = [NSString stringWithFormat:@"douyin|%@|%@",
            item[@"conversationID"], item[@"shortID"]];
        if (self.runtime.sessionsByIdentity[identity] != nil) {
            continue;
        }
        NSData *avatarData = item[@"avatarData"];
        MFPlatformQuickReplySession *session = [self.runtime upsertIdentity:identity
            nickname:item[@"nickname"] avatarData:avatarData realAvatar:avatarData.length > 0];
        if (session == nil) {
            break;
        }
        if (avatarData.length > 0) {
            session.avatarSourceKey = item[@"avatarSourceKey"];
        }
        BOOL routeKnown = [item[@"transferTypeKnown"] boolValue];
        session.nativeOrder = MFDouyinCachedOrderBase + restored;
        session.nativeOrderKnown = YES;
        session.conversationType = [item[@"conversationType"] unsignedLongLongValue];
        session.douyinRouteEligibilityVerified = routeKnown;
        session.douyinTransferTypeKnown = routeKnown;
        session.douyinTransferType = [item[@"transferType"] unsignedLongLongValue];
        session.douyinModelType = [item[@"modelType"] longLongValue];
        session.douyinServiceType = [item[@"serviceType"] longLongValue];
        session.unreadStateKnown = YES;
        session.hasUnread = [item[@"hasUnread"] boolValue];
        restored += 1;
    }
    NSLog(@"[MeiFlow] douyin-inventory-cache event=restored items=%lu restored=%lu fileLeavesProcess=0 identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
          (unsigned long)items.count, (unsigned long)restored);
    if (restored > 0) {
        self.douyinLiveInventoryKnown = YES;
        [self.runtime publishSessions];
    }
}

// The current list as Douyin will next restore it, written off the main
// thread at most every two seconds.
- (void)scheduleDouyinInventoryCacheSave {
    if (self.douyinInventoryCacheSaveScheduled) {
        return;
    }
    self.douyinInventoryCacheSaveScheduled = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil) {
            return;
        }
        strongSelf.douyinInventoryCacheSaveScheduled = NO;
        [strongSelf saveDouyinInventoryCacheNow];
    });
}

- (void)saveDouyinInventoryCacheNow {
    MFQuickReplyPseudonymKeyMaterial *keyMaterial = self.douyinPseudonymKeyMaterial;
    NSURL *directory = [self.runtime douyinInventoryCacheDirectory];
    if (keyMaterial == nil || directory == nil) {
        return;
    }
    NSArray<MFPlatformQuickReplySession *> *sessions =
        [self.runtime.sessionsByIdentity.allValues sortedArrayUsingComparator:^NSComparisonResult(
            MFPlatformQuickReplySession *left, MFPlatformQuickReplySession *right) {
        if (left.nativeOrder != right.nativeOrder) {
            return left.nativeOrder < right.nativeOrder ? NSOrderedAscending : NSOrderedDescending;
        }
        return [left.clientRecordID compare:right.clientRecordID];
    }];
    NSMutableArray<NSDictionary<NSString *, id> *> *items = [NSMutableArray array];
    for (MFPlatformQuickReplySession *session in sessions) {
        NSArray<NSString *> *components = MFDouyinIdentityComponents(session.identity);
        if (components == nil) {
            continue;
        }
        [items addObject:@{
            @"conversationID": components[0], @"shortID": components[1],
            @"conversationType": @(session.conversationType),
            @"transferType": @(session.douyinTransferType),
            @"modelType": @(session.douyinModelType),
            @"serviceType": @(session.douyinServiceType),
            @"transferTypeKnown": session.douyinRouteEligibilityVerified &&
                session.douyinTransferTypeKnown ? @YES : @NO,
            @"hasUnread": session.unreadStateKnown && session.hasUnread ? @YES : @NO,
            @"nickname": session.nickname ?: @"",
            @"avatarData": session.avatarIsPlaceholder ? [NSData data] : (session.avatarData ?: [NSData data]),
            @"avatarSourceKey": session.avatarIsPlaceholder ? @"" : (session.avatarSourceKey ?: @""),
        }];
    }
    NSString *keyID = [keyMaterial.keyID copy];
    static dispatch_queue_t queue;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        queue = dispatch_queue_create("com.xcode.meiflow.douyin-inventory-cache", DISPATCH_QUEUE_SERIAL);
    });
    dispatch_async(queue, ^{
        NSError *error = nil;
        BOOL saved = MFDouyinInventoryCacheSave(directory, keyID, items, &error);
        MFVerboseLog(@"[MeiFlow] douyin-inventory-cache event=saved items=%lu saved=%d reason=%ld fileLeavesProcess=0 identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
              (unsigned long)items.count, saved, (long)error.code);
    });
}

- (BOOL)installDouyinNotificationIdentityHandler {
    if (self.runtime.platform != MFQuickReplyPlatformDouyin) {
        return NO;
    }
    __weak typeof(self) weakSelf = self;
    return [MFPlatformQuickReplyTransport
        setClientNotificationIdentityHandler:^(
            NSData *challengeKey,
            NSArray<NSData *> *candidateTokens,
            MFPlatformQuickReplyClientNotificationIdentityCompletion
                completion) {
            typeof(self) strongSelf = weakSelf;
            if (strongSelf == nil ||
                !strongSelf.runtime.liveDisplayHasCompletedPublication) {
                completion(nil, @"not-ready");
                return;
            }
            NSMutableArray<NSDictionary<NSString *, id> *> *records =
                [NSMutableArray array];
            for (MFPlatformQuickReplySession *session in
                    strongSelf.runtime.sessionsByIdentity.allValues) {
                if (session.clientRecordID.length != 36 ||
                    session.opaqueHandle.length == 0 ||
                    session.notificationIdentityCandidates.count == 0) {
                    continue;
                }
                [records addObject:@{
                    @"clientRecordID": session.clientRecordID,
                    @"identityCandidates": session.notificationIdentityCandidates
                }];
            }
            NSString *reason = nil;
            NSString *recordID = MFNotificationIdentityResolveUniqueClientRecordID(
                challengeKey, candidateTokens, records,
                strongSelf.runtime.bundleIdentifier, &reason);
            NSLog(@"[MeiFlow] douyin-notification-identity event=resolution-result currentRecords=%lu challengeTokens=%lu resolverMatched=%d reason=%@ candidateValuesLogged=0 identityLogged=0 recordIDLogged=0 tokenLogged=0",
                  (unsigned long)records.count,
                  (unsigned long)candidateTokens.count,
                  recordID.length > 0, reason ?: @"not-ready");
            completion(recordID, recordID.length > 0 ? @"matched" : (reason ?: @"not-found"));
        }];
}

- (void)publishDouyinLiveDisplaySessions {
    MFQuickReplyPseudonymKeyMaterial *keyMaterial = self.douyinPseudonymKeyMaterial;
    if (keyMaterial.key.length != 32 ||
        [[NSUUID alloc] initWithUUIDString:keyMaterial.keyID] == nil) {
        NSLog(@"[MeiFlow] douyin-live-display event=publish-rejected reason=pseudonym-key-unavailable keyValueLogged=0 keyIDLogged=0 identityLogged=0 avatarBytesLogged=0");
        return;
    }
    if (self.runtime.publishInFlight || self.runtime.unreadDeltaInFlight) {
        self.runtime.publishPending = YES;
        return;
    }
    if (!self.douyinLiveInventoryKnown) {
        return;
    }
    NSArray<MFPlatformQuickReplySession *> *sessions =
        [self.runtime.sessionsByIdentity.allValues
            sortedArrayUsingComparator:^NSComparisonResult(
                MFPlatformQuickReplySession *left,
                MFPlatformQuickReplySession *right) {
            if (left.nativeOrderKnown != right.nativeOrderKnown) {
                return left.nativeOrderKnown ? NSOrderedAscending : NSOrderedDescending;
            }
            if (left.nativeOrder != right.nativeOrder) {
                return left.nativeOrder < right.nativeOrder ?
                    NSOrderedAscending : NSOrderedDescending;
            }
            return [left.clientRecordID compare:right.clientRecordID];
        }];
    NSMutableArray<NSDictionary<NSString *, id> *> *items = [NSMutableArray array];
    NSMutableDictionary<NSString *, MFPlatformQuickReplySession *> *submittedSessions =
        [NSMutableDictionary dictionary];
    NSMutableSet<NSData *> *pseudonyms = [NSMutableSet set];
    uint32_t ordinal = 0;
    NSUInteger activationAvailableCount = 0;
    NSUInteger skippedCount = 0;
    for (MFPlatformQuickReplySession *session in sessions) {
        NSArray<NSString *> *components = MFDouyinIdentityComponents(session.identity);
        if (session.stableSessionPseudonym.length != 32 && components != nil) {
            session.stableSessionPseudonym = MFDouyinStableSessionPseudonym(
                keyMaterial.key, components[0], components[1]);
        }
        if (session.notificationIdentityCandidates.count == 0 && components != nil) {
            session.notificationIdentityCandidates =
                MFDouyinNotificationIdentityCandidates(components[0], components[1]);
        }
        if (components == nil || session.clientRecordID.length != 36 ||
            session.stableSessionPseudonym.length != 32 ||
            [pseudonyms containsObject:session.stableSessionPseudonym] ||
            session.avatarData.length > MFQuickReplyAvatarByteLimit) {
            skippedCount += 1;
            continue;
        }
        [pseudonyms addObject:session.stableSessionPseudonym];
        BOOL activationAvailable = session.douyinRouteEligibilityVerified &&
            session.douyinTransferTypeKnown;
        activationAvailableCount += activationAvailable;
        [items addObject:@{
            @"clientRecordID": session.clientRecordID,
            @"stableSessionPseudonym": session.stableSessionPseudonym,
            @"ordinal": @(ordinal++),
            @"avatarData": session.avatarIsPlaceholder ? [NSData data] :
                (session.avatarData ?: [NSData data]),
            @"nickname": session.nickname ?: @"",
            @"selected": @([session.identity isEqualToString:self.runtime.selectedIdentity]),
            @"hasUnread": session.unreadStateKnown && session.hasUnread ? @YES : @NO,
            @"activationAvailable": @(activationAvailable)
        }];
        submittedSessions[session.clientRecordID] = session;
    }
    NSString *pseudonymKeyID = [keyMaterial.keyID copy];
    NSUInteger submittedItemCount = items.count;
    NSArray<MFPlatformQuickReplySession *> *publishedSessions = submittedSessions.allValues;
    __weak typeof(self) weakSelf = self;
    [self.runtime submitLiveDisplayItems:items
                        sessions:submittedSessions
                  pseudonymKeyID:pseudonymKeyID
              inventoryAvailable:YES
                    stillCurrent:^BOOL {
        return [weakSelf.douyinPseudonymKeyMaterial.keyID isEqualToString:pseudonymKeyID];
    }
             sessionStillCurrent:nil
                       onCurrent:^{
        for (MFPlatformQuickReplySession *session in publishedSessions) {
            session.unreadPublicationDirty = NO;
        }
        [weakSelf scheduleDouyinInventoryCacheSave];
    }
                         settled:^(uint64_t revision, NSUInteger mappingCount,
                                   BOOL accepted, BOOL current, NSString *reason) {
        MFVerboseLog(@"[MeiFlow] douyin-live-display event=publish-completed revision=%llu items=%lu skipped=%lu mappings=%lu accepted=%d current=%d activationAvailable=%lu reason=%@ storeWrite=0 identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
              (unsigned long long)revision,
              (unsigned long)submittedItemCount, (unsigned long)skippedCount,
              (unsigned long)mappingCount, accepted, current,
              (unsigned long)activationAvailableCount, reason);
    }];
}
