// What the QQ side does when a controller appears (audit D6, second step:
// the QQ half of the former shared observation): the recent list, a chat and
// the data line each report their identity; the runtime dispatches here by
// platform identifier.
- (void)observeControllerDidAppear:(UIViewController *)controller {
    if (!self.runtime.started || controller == nil) {
        return;
    }
    NSString *className = NSStringFromClass(controller.class);
    if ([self.runtime.platformIdentifier isEqualToString:@"qq"] &&
        !self.qqDiagnosticRecentListenerRegistered) {
        [self.runtime registerQQUnreadListenerIfPossible];
    }
    NSString *identity = nil;
    if ([className isEqualToString:MFObservedQQRecentControllerClass]) {
        self.runtime.latestQQRecentController = controller;
        [self emitQQListTopologyForController:controller];
        self.runtime.selectedIdentity = nil;
        [self refreshQQInventoryFromController:controller attempt:0];
        MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-list-visible sessionCount=%lu inventoryScheduled=1 selectedCleared=1 identityLogged=0",
              (unsigned long)self.runtime.sessionsByIdentity.count);
        [[MFGlobalDockActivationCoordinator sharedCoordinator]
            restoreOriginIfNavigationReturnedToRoot:
                controller.navigationController];
        return;
    } else if (([className hasSuffix:@"C2CAIOChatViewController"] ||
         [className hasSuffix:@"GroupAIOChatViewController"])) {
        identity = MFObservedQQIdentityFromController(controller);
        if (identity.length > 0) {
            MFPlatformQuickReplySession *session = [self.runtime upsertIdentity:identity
                nickname:controller.title ?: @""
                avatarData:self.runtime.pendingAvatarData
                realAvatar:self.runtime.pendingAvatarData.length > 0];
            if (self.runtime.pendingQQContact != nil) {
                session.nativeAnchor = self.runtime.pendingQQContact;
                NSString *avatarURL =
                    MFObservedQQAvatarURLFromCurrentContact(
                        self.runtime.pendingQQContact);
                [self.runtime scheduleAvatarLoadForSession:session
                    URLStrings:avatarURL.length > 0 ? @[avatarURL] : nil];
            }
            if (self.runtime.latestQQListPart != nil) {
                session.connectorAnchor = self.runtime.latestQQListPart;
            }
            session.listController = self.runtime.latestQQRecentController;
            self.runtime.pendingQQContact = nil;
            self.runtime.pendingAvatarData = nil;
        }
    } else if ([className isEqualToString:
                    MFObservedQQDataLineController]) {
        identity = MFObservedQQIdentityFromCurrentContact(
            self.runtime.pendingQQContact);
        if ([identity hasPrefix:@"qq-special|dataline|"]) {
            MFPlatformQuickReplySession *session = [self.runtime upsertIdentity:identity
                nickname:controller.title ?: @""
                avatarData:self.runtime.pendingAvatarData
                realAvatar:self.runtime.pendingAvatarData.length > 0];
            session.nativeAnchor = self.runtime.pendingQQContact;
            session.connectorAnchor = self.runtime.latestQQListPart;
            session.listController = self.runtime.latestQQRecentController;
        } else {
            // Opened some other way than from its list row (the Dock, the
            // device entry of the contacts tab): the chat says what it is.
            identity = MFObservedQQIdentityFromController(controller);
        }
        self.runtime.pendingQQContact = nil;
        self.runtime.pendingAvatarData = nil;
    }
    if (identity.length > 0) {
        MFPlatformQuickReplySession *observedSession =
            self.runtime.sessionsByIdentity[identity];
        if (observedSession != nil) {
            observedSession.unreadPublicationDirty |=
                !observedSession.unreadStateKnown || observedSession.hasUnread;
            observedSession.unreadStateKnown = YES;
            observedSession.hasUnread = NO;
        }
        self.runtime.selectedIdentity = identity;
        [self.runtime publishSessions];
        [self.runtime completePendingActivationWithIdentity:identity
                                          controller:controller];
        MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=conversation-observed platform=%@ sessionCount=%lu selected=1 nativeAnchor=%d connectorAnchor=%d identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
              self.runtime.platformIdentifier,
              (unsigned long)self.runtime.sessionsByIdentity.count,
              self.runtime.sessionsByIdentity[identity].nativeAnchor != nil ||
                self.runtime.sessionsByIdentity[identity].listIndexPath != nil,
              self.runtime.sessionsByIdentity[identity].connectorAnchor != nil ||
                self.runtime.sessionsByIdentity[identity].listController != nil);
    }
}
