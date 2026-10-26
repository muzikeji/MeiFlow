- (void)publishNotificationRequestOutcome:(MFSmallWindowRequestOutcome *)outcome {
    if (outcome == nil || self.admissionController.activeNotificationOutcome != outcome) {
        return;
    }
    NSDictionary<NSString *, id> *snapshot = outcome.snapshot;
    // Publish feedback while this exact outcome still owns the mutation turn;
    // an asynchronously delivered old result must not touch a newer window.
    if (outcome.isTerminal && !outcome.isSuccess &&
        ![snapshot[@"source"] isEqual:@"external-application"] &&
        [snapshot[@"stage"] isEqualToString:@"failed"] &&
        ![snapshot[@"reason"] isEqualToString:@"window-close-requested"] &&
        MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES)) {
        // The App ran its own route to the identified chat but did not confirm
        // the arrival in time: it is usually there by now, so no notice over it.
        BOOL routedUnconfirmed =
            [snapshot[@"reason"] isEqualToString:@"settle-failed"] ||
            [snapshot[@"reason"] isEqualToString:@"settle-timeout"];
        if (!outcome.windowCommitted) {
            [MFSmallWindowShellPresenter announceNotificationWindowFailure];
        } else if (routedUnconfirmed) {
            NSLog(@"[MeiFlow] notification-small-window stage=conversation-routed-unconfirmed bundle=%@ reason=%@ noticeShown=0",
                  outcome.bundleIdentifier, snapshot[@"reason"]);
        } else {
            MFSmallWindowService *worker = [self.routingComponent serviceFacadeForBundleIdentifier:outcome.bundleIdentifier];
            MFSmallWindowSessionRecord *record = [self.routingComponent.sessionRegistry
                recordForBundleIdentifier:outcome.bundleIdentifier];
            if (worker != nil && record.sessionContext == worker.context &&
                [worker.context.notificationRequestIdentifier isEqualToString:outcome.requestIdentifier] &&
                !worker.context.isTransitionInFlight && !record.isTransitionInFlight) {
                [worker.context.presenter presentNotificationConversationFailure];
            }
        }
    }

    void (^handler)(NSDictionary<NSString *, id> *) =
        self.routingComponent.notificationOutcomeHandler;
    if (outcome.isTerminal) {
        self.admissionController.activeNotificationOutcome = nil;
        self.routingComponent.notificationOutcomeHandler = nil;
    }
    // Observers cannot reenter admission while the current route is mutating
    // its registry. Preserve immutable phase snapshots in main-queue order.
    dispatch_async(dispatch_get_main_queue(), ^{
        if (handler != nil) {
            handler(snapshot);
        }
        [NSNotificationCenter.defaultCenter
            postNotificationName:MFSmallWindowRequestOutcomeDidChangeNotification
                          object:self
                        userInfo:snapshot];
    });
}

- (void)prepareForUserDockSelectionFromWorker:(MFSmallWindowService *)worker {
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    if (!NSThread.isMainThread || root == nil || worker == nil ||
        [root.routingComponent serviceFacadeForBundleIdentifier:worker.context.bundleIdentifier] != worker) return;
    MFSmallWindowSessionRecord *record = [root.routingComponent.sessionRegistry
        recordForBundleIdentifier:worker.context.bundleIdentifier];
    if (record == nil || record.sessionContext != worker.context) return;
    // A valid explicit Dock target supersedes the outstanding notification
    // intent. Issued native work still owns the platform slot until ACK/TTL.
    [root finishNotificationRequestWithIdentifier:root.admissionController.activeNotificationOutcome.requestIdentifier
        reason:@"superseded-by-dock-selection" superseded:YES];
}

- (void)finishNotificationRequestWithIdentifier:(NSString *)identifier
                                        reason:(NSString *)reason
                                    superseded:(BOOL)superseded {
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    MFSmallWindowRequestOutcome *outcome = root.admissionController.activeNotificationOutcome;
    if (identifier.length == 0 ||
        ![outcome.requestIdentifier isEqualToString:identifier] ||
        ![outcome finishWithReason:reason superseded:superseded]) {
        return;
    }
    for (MFSmallWindowService *worker in root.routingComponent.serviceFacadeWorkersSnapshot) {
        MFSmallWindowSessionContext *context = worker.context;
        if ([context.notificationRequestIdentifier isEqualToString:identifier]) {
            NSString *transportRequestIdentifier =
                context.notificationActivationTransportRequestIdentifier;
            context.notificationActivationTransportRequestIdentifier = nil;
            context.pendingNotificationConversationIdentifier = nil;
            context.notificationConversationActivationGeneration += 1;
            context.notificationRequestIdentifier = nil;
            if (transportRequestIdentifier.length > 0) {
                [MFPlatformQuickReplyTransport
                    cancelPendingRequestForBundleIdentifier:
                        context.bundleIdentifier
                    requestIdentifier:transportRequestIdentifier];
            }
        }
    }
    NSIndexSet *cancelledRequests =
        [root.admissionController.pendingOpenRequests indexesOfObjectsPassingTest:^BOOL(
            NSDictionary<NSString *, id> *request,
            __unused NSUInteger index,
            __unused BOOL *stop) {
        return [request[@"notificationRequestIdentifier"]
            isEqualToString:identifier];
    }];
    [root.admissionController.pendingOpenRequests removeObjectsAtIndexes:cancelledRequests];
    [root publishNotificationRequestOutcome:outcome];
}

- (void)commitNotificationRequestForWorker:(MFSmallWindowService *)worker {
    MFSmallWindowRequestOutcome *outcome = self.admissionController.activeNotificationOutcome;
    if (worker == nil ||
        ![outcome.requestIdentifier isEqualToString:
            worker.context.notificationRequestIdentifier] ||
        ![outcome.bundleIdentifier isEqualToString:worker.context.bundleIdentifier]) {
        return;
    }
    if ([outcome markWindowCommitted]) {
        [self publishNotificationRequestOutcome:outcome];
    }
    if (outcome.goal == MFSmallWindowRequestGoalConversationWindow &&
        worker.context.pendingNotificationConversationIdentifier.length == 0 &&
        [outcome finishConversationWithSuccess:NO
            reason:@"conversation-identity-unavailable-app-window-opened"]) {
        [self publishNotificationRequestOutcome:outcome];
    }
}

- (void)finishNotificationConversationForWorker:(MFSmallWindowService *)worker
                              requestIdentifier:(NSString *)identifier
                                        success:(BOOL)success
                                         reason:(NSString *)reason {
    MFSmallWindowRequestOutcome *outcome = self.admissionController.activeNotificationOutcome;
    if (worker == nil ||
        ![worker.context.notificationRequestIdentifier isEqualToString:identifier] ||
        ![outcome.requestIdentifier isEqualToString:identifier] ||
        ![outcome.bundleIdentifier isEqualToString:worker.context.bundleIdentifier]) {
        return;
    }
    if ([outcome finishConversationWithSuccess:success reason:reason]) {
        [self publishNotificationRequestOutcome:outcome];
    }
}
