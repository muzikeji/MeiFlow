- (void)noteQQRecentContactDiagnosticEvent:(NSString *)source
                            argumentPresent:(BOOL)argumentPresent {
    (void)argumentPresent;
    MFQQInventoryRefreshDecision refreshDecision =
        MFQQInventoryRefreshDecisionMake(
            MFQQInventoryEventRecentContactsChanged);
    if (refreshDecision.scheduleFullReplacement) {
        [self scheduleUnreadDiagnosticForSource:source ?: @"qq-listener"];
    }
}

- (void)scheduleUnreadDiagnosticForSource:(NSString *)source {
    if (!NSThread.isMainThread) {
        NSString *sourceCopy = [source copy] ?: @"unknown";
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf scheduleUnreadDiagnosticForSource:sourceCopy];
        });
        return;
    }
    if (!self.started) {
        return;
    }
    self.unreadDiagnosticSourceEventCount += 1;
    self.unreadDiagnosticLastSource = source.length > 0 ? source : @"unknown";
    if ([self.platformIdentifier isEqualToString:@"qq"]) {
        self.qqLiveRefreshDirtySequence += 1;
        if (!self.unreadDiagnosticScheduled) {
            self.unreadDiagnosticScheduled = YES;
            self.qqLiveRefreshBatchSequence += 1;
            self.qqLiveRefreshBatchStartedAt = [NSDate date];
        }
        uint64_t batchSequence = self.qqLiveRefreshBatchSequence;
        uint64_t dirtySequence = self.qqLiveRefreshDirtySequence;
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
            (int64_t)(MFObservedQQLiveRefreshDebounce * NSEC_PER_SEC)),
            dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            if (strongSelf == nil ||
                !strongSelf.unreadDiagnosticScheduled ||
                strongSelf.qqLiveRefreshBatchSequence != batchSequence) {
                return;
            }
            NSTimeInterval elapsed = [NSDate.date timeIntervalSinceDate:
                strongSelf.qqLiveRefreshBatchStartedAt ?: NSDate.date];
            if (strongSelf.qqLiveRefreshDirtySequence != dirtySequence &&
                elapsed < MFObservedQQLiveRefreshMaximumLatency) {
                return;
            }
            strongSelf.qqLiveRefreshBatchStartedAt = nil;
            [strongSelf drainUnreadDiagnostic];
        });
        return;
    }
    if (self.unreadDiagnosticScheduled) {
        return;
    }
    self.unreadDiagnosticScheduled = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFObservedUnreadDiagnosticDebounce * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil || !strongSelf.unreadDiagnosticScheduled) {
            return;
        }
        [strongSelf drainUnreadDiagnostic];
    });
}

- (void)drainUnreadDiagnostic {
    NSAssert(NSThread.isMainThread,
             @"Unread diagnostic drains on the main thread.");
    NSUInteger sourceEventCount = self.unreadDiagnosticSourceEventCount;
    NSString *source = self.unreadDiagnosticLastSource ?: @"unknown";
    self.unreadDiagnosticSourceEventCount = 0;
    self.unreadDiagnosticLastSource = @"";
    self.unreadDiagnosticScheduled = NO;

    if ([self.platformIdentifier isEqualToString:@"qq"]) {
        BOOL refreshed = [self refreshQQLiveDisplayInventoryFromController:
            self.latestQQRecentController];
        NSLog(@"[MeiFlow] qq-live-display event=event-refresh source=%@ sourceEvents=%lu refreshed=%d fullReplacement=1 unreadDeltaPublished=0 identityLogged=0",
              source, (unsigned long)sourceEventCount, refreshed);
        return;
    }

    NSMutableArray<NSDictionary<NSString *, id> *> *changes =
        [NSMutableArray array];
    NSMutableDictionary<NSString *, NSNumber *> *stateByIdentity =
        [NSMutableDictionary dictionary];
    if ([self.platformIdentifier isEqualToString:@"qq"]) {
        UIViewController *controller = self.latestQQRecentController;
        id part = nil;
        NSArray *contacts = nil;
        NSDictionary *indexMap = nil;
        UICollectionView *collection = nil;
        BOOL listReady = [self qqListContextFromController:controller
                                                      part:&part
                                                  contacts:&contacts
                                                  indexMap:&indexMap
                                                collection:&collection];
        Class contactClass = NSClassFromString(
            MFObservedQQCurrentContactClass);
        NSUInteger unreadKnownCount = 0;
        NSUInteger unreadPositiveCount = 0;
        if (listReady) {
            for (id contact in contacts) {
                NSString *identity =
                    MFObservedQQIdentityFromCurrentContact(contact);
                MFPlatformQuickReplySession *session =
                    self.sessionsByIdentity[identity];
                int64_t unread = 0;
                BOOL known = identity.length > 0 && session != nil &&
                    MFObservedInvokeSignedIntegerGetter(
                        contact, contactClass, @"unreadCnt", "q16@0:8",
                        @"QQ", MFObservedQQUnreadCountOffset, &unread);
                if (!known) {
                    continue;
                }
                BOOL hasUnread = unread > 0;
                unreadKnownCount += 1;
                unreadPositiveCount += hasUnread;
                stateByIdentity[identity] = @(hasUnread);
                if (session.opaqueHandle.length > 0 &&
                    (!session.unreadStateKnown ||
                     session.hasUnread != hasUnread)) {
                    [changes addObject:@{
                        @"opaqueHandle": session.opaqueHandle,
                        @"hasUnread": @(hasUnread)
                    }];
                }
            }
        }
        NSLog(@"[MeiFlow] platform-quick-reply-unread event=foreground-scan platform=qq source=%@ sourceEvents=%lu debounceMilliseconds=%ld listReady=%d listCount=%lu unreadKnownCount=%lu unreadPositiveSessionCount=%lu changedCount=%lu syncListInvoked=0 unreadValuesLogged=0 identityLogged=0 contentCaptured=0",
              source,
              (unsigned long)sourceEventCount,
              (long)llround(MFObservedUnreadDiagnosticDebounce * 1000.0),
              listReady,
              (unsigned long)contacts.count,
              (unsigned long)unreadKnownCount,
              (unsigned long)unreadPositiveCount,
              (unsigned long)changes.count);
        [self publishUnreadChanges:changes stateByIdentity:stateByIdentity];
        return;
    }

    Class baseClass = NSClassFromString(
        MFObservedDouyinBaseDataControllerClass);
    id baseController = MFObservedInvokeClassObjectGetter(
        baseClass, @"sharedInstance", @"AwemeCore",
        MFObservedDouyinBaseDataControllerSharedOffset);
    NSArray *models = MFObservedInvokeObjectGetter(
        baseController, baseClass, @"chatArray", @"AwemeCore",
        MFObservedDouyinBaseChatArrayOffset);
    BOOL countWithinBound = [models isKindOfClass:NSArray.class] &&
        models.count <= MFObservedMaximumSessions;
    Class modelClass = NSClassFromString(MFObservedDouyinChatModelClass);
    NSUInteger eligibleModelCount = 0;
    NSUInteger unreadKnownCount = 0;
    NSUInteger unreadPositiveCount = 0;
    if (countWithinBound) {
        for (id model in models) {
            if (modelClass == Nil || ![model isKindOfClass:modelClass]) {
                continue;
            }
            BOOL fromIM = NO;
            BOOL fromIMKnown = MFObservedInvokeBoolGetter(
                model, modelClass, @"isFromIMSDK", @"AwemeCore",
                MFObservedDouyinIsFromIMSDKOffset, &fromIM);
            if (!fromIMKnown || !fromIM) {
                continue;
            }
            eligibleModelCount += 1;
            NSDictionary *values = [self douyinIdentityValuesFromModel:model];
            NSString *identity = values == nil ? nil :
                [NSString stringWithFormat:@"douyin|%@|%@",
                    values[@"conversationID"], values[@"shortID"]];
            MFPlatformQuickReplySession *session =
                self.sessionsByIdentity[identity];
            int64_t unread = 0;
            BOOL known = identity.length > 0 && session != nil &&
                MFObservedInvokeSignedIntegerGetter(
                    model, modelClass, @"unreadCount", "q16@0:8",
                    @"AwemeCore", MFObservedDouyinUnreadCountOffset,
                    &unread);
            if (!known) {
                continue;
            }
            BOOL hasUnread = unread > 0;
            unreadKnownCount += 1;
            unreadPositiveCount += hasUnread;
            stateByIdentity[identity] = @(hasUnread);
            if (session.opaqueHandle.length > 0 &&
                (!session.unreadStateKnown || session.hasUnread != hasUnread)) {
                [changes addObject:@{
                    @"opaqueHandle": session.opaqueHandle,
                    @"hasUnread": @(hasUnread)
                }];
            }
        }
    }
    NSLog(@"[MeiFlow] platform-quick-reply-unread event=foreground-scan platform=douyin source=%@ sourceEvents=%lu debounceMilliseconds=%ld baseControllerPresent=%d modelCount=%lu countWithinBound=%d compatibleModel=1 eligibleModelCount=%lu unreadKnownCount=%lu unreadPositiveSessionCount=%lu changedCount=%lu unreadValuesLogged=0 identityLogged=0 contentCaptured=0",
          source,
          (unsigned long)sourceEventCount,
          (long)llround(MFObservedUnreadDiagnosticDebounce * 1000.0),
          baseController != nil,
          (unsigned long)models.count,
          countWithinBound,
          (unsigned long)eligibleModelCount,
          (unsigned long)unreadKnownCount,
          (unsigned long)unreadPositiveCount,
          (unsigned long)changes.count);
    [self publishUnreadChanges:changes stateByIdentity:stateByIdentity];
}

- (void)publishUnreadChanges:
        (NSArray<NSDictionary<NSString *, id> *> *)changes
                    stateByIdentity:
        (NSDictionary<NSString *, NSNumber *> *)stateByIdentity {
    if (changes.count == 0) {
        for (NSString *identity in stateByIdentity) {
            MFPlatformQuickReplySession *session =
                self.sessionsByIdentity[identity];
            session.unreadStateKnown = YES;
            session.hasUnread = [stateByIdentity[identity] boolValue];
        }
        return;
    }
    if (self.unreadDeltaInFlight) {
        self.unreadDeltaPending = YES;
        return;
    }
    self.unreadDeltaInFlight = YES;
    NSDictionary<NSString *, NSNumber *> *states = [stateByIdentity copy];
    __weak typeof(self) weakSelf = self;
    BOOL submitted = [MFPlatformQuickReplyTransport
        publishClientUnreadStateChanges:changes
        completion:^(BOOL accepted) {
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil) {
            return;
        }
        strongSelf.unreadDeltaInFlight = NO;
        if (accepted) {
            for (NSString *identity in states) {
                MFPlatformQuickReplySession *session =
                    strongSelf.sessionsByIdentity[identity];
                session.unreadStateKnown = YES;
                session.hasUnread = [states[identity] boolValue];
            }
        }
        NSLog(@"[MeiFlow] platform-quick-reply-unread event=client-completed platform=%@ requested=%lu accepted=%d pending=%d identityLogged=0 contentCaptured=0",
              strongSelf.platformIdentifier,
              (unsigned long)changes.count,
              accepted,
              strongSelf.unreadDeltaPending);
        if (strongSelf.unreadDeltaPending) {
            strongSelf.unreadDeltaPending = NO;
            [strongSelf scheduleUnreadDiagnosticForSource:@"pending-event"];
        }
    }];
    if (!submitted) {
        self.unreadDeltaInFlight = NO;
        self.unreadDeltaPending = YES;
    }
}
