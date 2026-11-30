// QQ and Douyin publish their pseudonymous live inventory the same way (434,
// audit R19). The platform builds the items and its gates; this submits them:
// skip an unchanged inventory, number the publication, keep one in flight (a
// newer inventory waits as publishPending and goes out when it settles),
// remember the server's handle mappings for the current connection, and
// accept them only for the exact publication that is still current, with
// every mapped session still the live one. The transport always settles the
// completion, also when it refuses to submit.
- (void)submitLiveDisplayItems:(NSArray<NSDictionary<NSString *, id> *> *)items
                      sessions:(NSDictionary<NSString *, MFPlatformQuickReplySession *> *)sessions
                pseudonymKeyID:(NSString *)pseudonymKeyID
            inventoryAvailable:(BOOL)inventoryAvailable
                  stillCurrent:(BOOL (^)(void))stillCurrent
           sessionStillCurrent:(BOOL (^)(MFPlatformQuickReplySession *session))sessionStillCurrent
                     onCurrent:(void (^)(void))onCurrent
                       settled:(void (^)(uint64_t revision, NSUInteger mappingCount,
                                         BOOL accepted, BOOL current, NSString *reason))settled {
    if (self.liveDisplayHasCompletedPublication &&
        inventoryAvailable == self.lastCompletedLiveDisplayInventoryAvailable &&
        (!inventoryAvailable || self.sessionsByHandle.count == items.count) &&
        [items isEqualToArray:self.lastCompletedLiveDisplayItems]) {
        return;
    }
    // 2026-11-25 audit B39: SpringBoard already holds a complete inventory for
    // this connection and hosts no Dock for the platform while the user is in
    // the App itself, so a newer one would only cost the App the user is
    // looking at; it is held back and goes out when a Dock host attaches or
    // the App leaves the foreground. The first publication of a connection and
    // every revocation (an unavailable inventory) are never held back, and
    // neither is anything in the background (2026-11-27).
    if (inventoryAvailable && self.liveDisplayHasCompletedPublication &&
        self.lastCompletedLiveDisplayInventoryAvailable &&
        MFObservedApplicationInForeground() &&
        !MFQuickReplyDockDemandIsActive(self.platform)) {
        self.liveDisplayDeferredUntilDockDemand = YES;
        MFVerboseLog(@"[MeiFlow] platform-quick-reply event=live-display-deferred platform=%lu items=%lu cause=foreground-no-dock-host identityLogged=0 avatarBytesLogged=0",
              (unsigned long)self.platform, (unsigned long)items.count);
        return;
    }
    self.liveDisplayDeferredUntilDockDemand = NO;
    self.liveDisplayPublicationRevision += 1;
    uint64_t publicationRevision = self.liveDisplayPublicationRevision;
    NSString *generation = [self.processGeneration copy];
    NSString *submittedKeyID = [pseudonymKeyID copy];
    NSArray<NSDictionary<NSString *, id> *> *submittedItems = [items copy];
    NSDictionary<NSString *, MFPlatformQuickReplySession *> *capturedSessions =
        [sessions copy];
    uint64_t connectionRevision = self.clientConnectionRevision;
    self.publishInFlight = YES;
    self.liveDisplayHasCompletedPublication = NO;
    __weak typeof(self) weakSelf = self;
    [MFPlatformQuickReplyTransport
        publishLiveDisplayItems:submittedItems
        pseudonymKeyID:submittedKeyID
        revision:publicationRevision
        inventoryAvailable:inventoryAvailable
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
            stillCurrent() &&
            strongSelf.liveDisplayPublicationRevision == publicationRevision &&
            mappings.count == submittedItems.count;
        NSMutableDictionary<NSString *, MFPlatformQuickReplySession *> *nextSessionsByHandle =
            [NSMutableDictionary dictionary];
        NSMutableSet<NSString *> *mappedRecordIDs = [NSMutableSet set];
        for (NSDictionary<NSString *, NSString *> *mapping in current ? mappings : @[]) {
            NSString *recordID = mapping[@"clientRecordID"];
            NSString *handle = mapping[@"opaqueHandle"];
            MFPlatformQuickReplySession *captured = capturedSessions[recordID];
            if (recordID.length != 36 || handle.length != 36 || captured == nil ||
                [mappedRecordIDs containsObject:recordID] ||
                nextSessionsByHandle[handle] != nil ||
                strongSelf.sessionsByIdentity[captured.identity] != captured ||
                (sessionStillCurrent != nil && !sessionStillCurrent(captured))) {
                current = NO;
                break;
            }
            [mappedRecordIDs addObject:recordID];
            nextSessionsByHandle[handle] = captured;
        }
        if (current) {
            for (NSString *handle in nextSessionsByHandle) {
                nextSessionsByHandle[handle].opaqueHandle = handle;
            }
            strongSelf.sessionsByHandle = nextSessionsByHandle;
            strongSelf.lastCompletedLiveDisplayItems = submittedItems;
            strongSelf.liveDisplayHasCompletedPublication = YES;
            strongSelf.lastCompletedLiveDisplayInventoryAvailable = inventoryAvailable;
            if (onCurrent != nil) {
                onCurrent();
            }
        }
        strongSelf.publishInFlight = NO;
        BOOL republish = strongSelf.publishPending;
        strongSelf.publishPending = NO;
        settled(publicationRevision, mappings.count, accepted, current, reasonCode ?: @"unknown");
        // A newer inventory waiting behind this one publishes now; a rejected
        // or superseded one waits for the next inventory change.
        if (republish) {
            [strongSelf publishSessions];
        }
    }];
}
