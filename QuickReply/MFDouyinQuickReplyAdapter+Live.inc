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

- (BOOL)installDouyinNotificationIdentityHandler {
    if (self.platform != MFQuickReplyPlatformDouyin) {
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
                !strongSelf.liveDisplayHasCompletedPublication) {
                completion(nil, @"not-ready");
                return;
            }
            NSMutableArray<NSDictionary<NSString *, id> *> *records =
                [NSMutableArray array];
            for (MFPlatformQuickReplySession *session in
                    strongSelf.sessionsByIdentity.allValues) {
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
                strongSelf.bundleIdentifier, &reason);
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
    if (self.publishInFlight || self.unreadDeltaInFlight) {
        self.publishPending = YES;
        return;
    }
    if (!self.douyinLiveInventoryKnown) {
        return;
    }
    NSArray<MFPlatformQuickReplySession *> *sessions =
        [self.sessionsByIdentity.allValues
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
            @"selected": @([session.identity isEqualToString:self.selectedIdentity]),
            @"hasUnread": session.unreadStateKnown && session.hasUnread ? @YES : @NO,
            @"activationAvailable": @(activationAvailable)
        }];
        submittedSessions[session.clientRecordID] = session;
    }
    if (self.liveDisplayHasCompletedPublication &&
        self.lastCompletedLiveDisplayInventoryAvailable &&
        self.sessionsByHandle.count == items.count &&
        [items isEqualToArray:self.lastCompletedLiveDisplayItems]) {
        return;
    }
    self.liveDisplayPublicationRevision += 1;
    uint64_t publicationRevision = self.liveDisplayPublicationRevision;
    NSString *generation = [self.processGeneration copy];
    NSString *pseudonymKeyID = [keyMaterial.keyID copy];
    NSArray<NSDictionary<NSString *, id> *> *submittedItems = [items copy];
    NSDictionary<NSString *, MFPlatformQuickReplySession *> *capturedSessions =
        [submittedSessions copy];
    uint64_t connectionRevision = self.clientConnectionRevision;
    self.publishInFlight = YES;
    self.liveDisplayHasCompletedPublication = NO;
    __weak typeof(self) weakSelf = self;
    BOOL submitted = [MFPlatformQuickReplyTransport
        publishLiveDisplayItems:submittedItems
        pseudonymKeyID:pseudonymKeyID
        revision:publicationRevision
        inventoryAvailable:YES
        completion:^(BOOL accepted,
                     NSArray<NSDictionary<NSString *, NSString *> *> *mappings,
                     NSString *reasonCode) {
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil) {
            return;
        }
        if (accepted && strongSelf.clientConnectionRevision == connectionRevision) {
            [strongSelf rememberServerHandleMappings:mappings];
        }
        BOOL current = accepted &&
            strongSelf.clientConnectionRevision == connectionRevision &&
            [strongSelf.processGeneration isEqualToString:generation] &&
            [strongSelf.douyinPseudonymKeyMaterial.keyID isEqualToString:pseudonymKeyID] &&
            strongSelf.liveDisplayPublicationRevision == publicationRevision &&
            mappings.count == submittedItems.count;
        NSMutableDictionary<NSString *, MFPlatformQuickReplySession *> *nextSessionsByHandle =
            [NSMutableDictionary dictionary];
        for (NSDictionary<NSString *, NSString *> *mapping in current ? mappings : @[]) {
            NSString *recordID = mapping[@"clientRecordID"];
            NSString *handle = mapping[@"opaqueHandle"];
            MFPlatformQuickReplySession *captured = capturedSessions[recordID];
            if (handle.length != 36 || captured == nil ||
                strongSelf.sessionsByIdentity[captured.identity] != captured ||
                nextSessionsByHandle[handle] != nil) {
                current = NO;
                break;
            }
            nextSessionsByHandle[handle] = captured;
        }
        if (current) {
            for (NSString *handle in nextSessionsByHandle) {
                nextSessionsByHandle[handle].opaqueHandle = handle;
            }
            strongSelf.sessionsByHandle = nextSessionsByHandle;
            strongSelf.lastCompletedLiveDisplayItems = submittedItems;
            strongSelf.liveDisplayHasCompletedPublication = YES;
            strongSelf.lastCompletedLiveDisplayInventoryAvailable = YES;
            for (MFPlatformQuickReplySession *session in capturedSessions.allValues) {
                session.unreadPublicationDirty = NO;
            }
        }
        strongSelf.publishInFlight = NO;
        BOOL republish = strongSelf.publishPending;
        strongSelf.publishPending = NO;
        NSLog(@"[MeiFlow] douyin-live-display event=publish-completed revision=%llu items=%lu skipped=%lu mappings=%lu accepted=%d current=%d activationAvailable=%lu reason=%@ storeWrite=0 identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
              (unsigned long long)publicationRevision,
              (unsigned long)submittedItems.count, (unsigned long)skippedCount,
              (unsigned long)mappings.count, accepted, current,
              (unsigned long)activationAvailableCount, reasonCode ?: @"unknown");
        // A newer inventory waiting behind this one publishes now; a rejected
        // or superseded one waits for the next inventory change.
        if (republish) {
            [strongSelf publishDouyinLiveDisplaySessions];
        }
    }];
    if (!submitted) {
        self.publishInFlight = NO;
    }
}
