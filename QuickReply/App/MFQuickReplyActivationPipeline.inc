- (void)beginPendingActivationForSession:(MFPlatformQuickReplySession *)session
                              completion:
        (MFPlatformQuickReplyClientAcknowledgement)ack
                       navigationSurface:
        (nullable UINavigationController *)navigationSurface {
    if (session == nil || ack == nil) {
        return;
    }
    MFPlatformQuickReplyClientAcknowledgement superseded =
        self.pendingActivationAck;
    UINavigationController *supersededNavigation =
        self.pendingGlobalDockNavigation;
    self.pendingActivationSequence += 1;
    uint64_t sequence = self.pendingActivationSequence;
    BOOL qqActivation =
        [self.platformIdentifier isEqualToString:@"qq"];
    BOOL pendingQQRouteKeyReady = !qqActivation ||
        (MFQQDockChatTypeIsSupported(session.qqAvatarChatType) &&
         session.qqAvatarPeerUIN.length > 0);
    self.pendingActivationIdentity = [session.identity copy];
    self.pendingQQActivationPeerUIN = qqActivation ?
        [session.qqAvatarPeerUIN copy] : nil;
    self.pendingQQActivationChatType = qqActivation ?
        session.qqAvatarChatType : -1;
    self.pendingActivationAck = [ack copy];
    self.pendingGlobalDockNavigation = navigationSurface;
    MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=activation-pending platform=%@ deadlineMilliseconds=%.0f pendingQQRouteKeyReady=%d pendingQQChatType=%d identityLogged=0",
          self.platformIdentifier, MFObservedActivationDeadlineSeconds * 1000.0, pendingQQRouteKeyReady,
          self.pendingQQActivationChatType);
    if (superseded != nil) {
        [[MFGlobalDockActivationCoordinator sharedCoordinator]
            completeNavigationActivationForSurface:supersededNavigation
                                          accepted:NO];
        superseded(NO, @"superseded");
    }
    [self schedulePendingActivationSweepForSequence:sequence
                                           attempt:0];
}

// The native route settles on its own time (push animation, AIO load), so
// look again every 0.1 s until the deadline instead of only at its two ends.
static NSTimeInterval const MFObservedActivationSweepInterval = 0.1;

- (void)schedulePendingActivationSweepForSequence:(uint64_t)sequence
                                         attempt:(NSUInteger)attempt {
    NSUInteger lastAttempt = (NSUInteger)llround(
        MFObservedActivationDeadlineSeconds / MFObservedActivationSweepInterval);
    __weak typeof(self) weakSelf = self;
    dispatch_time_t when = attempt == 0 ? DISPATCH_TIME_NOW :
        dispatch_time(DISPATCH_TIME_NOW,
            (int64_t)(MFObservedActivationSweepInterval * NSEC_PER_SEC));
    dispatch_after(when, dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil ||
            strongSelf.pendingActivationSequence != sequence ||
            strongSelf.pendingActivationAck == nil) {
            return;
        }
        if ([strongSelf sweepPendingActivationForSequence:sequence]) {
            return;
        }
        if (attempt < lastAttempt) {
            [strongSelf schedulePendingActivationSweepForSequence:sequence
                                                         attempt:attempt + 1];
            return;
        }
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=activation-deadline platform=%@ settledIdentityPresent=0 matched=0 sweeps=%lu identityLogged=0",
              strongSelf.platformIdentifier, (unsigned long)attempt + 1);
        [strongSelf finishPendingActivationSuccess:NO
                                             reason:@"settle-failed"
                                           sequence:sequence];
    });
}

// YES once this sequence's activation has been answered.
- (BOOL)sweepPendingActivationForSequence:(uint64_t)sequence {
    for (UIViewController *controller in MFObservedContainedControllers()) {
        NSString *identity =
            [self.platformIdentifier isEqualToString:@"qq"] ?
                MFObservedQQIdentityFromController(controller) :
                MFObservedDouyinIdentityFromController(controller);
        [self completePendingActivationWithIdentity:identity
                                         controller:controller];
        if (self.pendingActivationSequence != sequence ||
            self.pendingActivationAck == nil) {
            return YES;
        }
    }
    return NO;
}

- (void)completePendingActivationWithIdentity:(NSString *)identity
                                    controller:
        (UIViewController *)controller {
    if (self.pendingActivationAck == nil) {
        return;
    }
    BOOL qqActivation =
        [self.platformIdentifier isEqualToString:@"qq"];
    BOOL pendingQQRouteKeyReady = qqActivation &&
        MFQQDockChatTypeIsSupported(self.pendingQQActivationChatType) &&
        self.pendingQQActivationPeerUIN.length > 0;
    NSString *settledPeerUIN = nil;
    int settledChatType = -1;
    BOOL settledQQRouteKeyReady = qqActivation && controller != nil &&
        MFObservedQQControllerRouteValues(controller, NULL,
            &settledPeerUIN, &settledChatType) &&
        MFQQDockChatTypeIsSupported(settledChatType) &&
        settledPeerUIN.length > 0;
    BOOL pendingQQRouteKeyMatches = pendingQQRouteKeyReady &&
        settledQQRouteKeyReady &&
        self.pendingQQActivationChatType == settledChatType &&
        [self.pendingQQActivationPeerUIN
            isEqualToString:settledPeerUIN];
    if (qqActivation) {
        // Only chat controllers are evidence; the sweep visits every controller.
        if (!settledQQRouteKeyReady) {
            return;
        }
        BOOL currentVisible = MFObservedQQChatControllerIsCurrentVisible(controller);
        BOOL settledOnScreen = MFQuickReplyControllerIsSettledOnScreen(controller);
        // Every chat controller on every 0.1 s sweep: verbose only.
        MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-production-settle-observed pendingQQRouteKeyReady=%d pendingQQChatType=%d settledQQRouteKeyReady=%d settledQQChatType=%d pendingQQRouteKeyMatches=%d currentVisible=%d settledOnScreen=%d identityLogged=0",
              pendingQQRouteKeyReady,
              self.pendingQQActivationChatType,
              settledQQRouteKeyReady, settledChatType,
              pendingQQRouteKeyMatches, currentVisible, settledOnScreen);
        if (!pendingQQRouteKeyMatches || !(currentVisible || settledOnScreen)) {
            return;
        }
    } else if (identity.length == 0 ||
               ![identity isEqualToString:self.pendingActivationIdentity] ||
               !(MFQuickReplyControllerIsOnCurrentVisibleSurface(controller) ||
                 MFQuickReplyControllerIsSettledOnScreen(controller))) {
        return;
    }
    if ([self.platformIdentifier isEqualToString:@"douyin"] &&
        controller != nil) {
        UINavigationController *navigation =
            controller.navigationController;
        UIViewController *top = navigation.topViewController;
        Class chatClass = NSClassFromString(MFObservedDouyinChatController);
        NSUInteger runtimeDepth = NSNotFound;
        BOOL exactChatTop = navigation != nil && top != nil &&
            MFObservedClassMatchesExpectedBase(
                top, chatClass, 3, &runtimeDepth) &&
            MFObservedControllerContainsDescendant(top, controller);
        if (exactChatTop) {
            self.pendingDouyinSettledController = top;
        }
        MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-return-destination-bound identityControllerPresent=1 navigationPresent=%d topPresent=%d topRuntimeDepth=%lu exactChatTop=%d controllerContained=%d destinationBound=%d identityLogged=0 contentCaptured=0",
              navigation != nil,
              top != nil,
              (unsigned long)runtimeDepth,
              exactChatTop,
              top != nil &&
                  MFObservedControllerContainsDescendant(top, controller),
              self.pendingDouyinSettledController != nil);
    }
    [self finishPendingActivationSuccess:YES
                                  reason:@"completed"
                                sequence:self.pendingActivationSequence];
}

- (void)finishPendingActivationSuccess:(BOOL)success
                                 reason:(NSString *)reason
                               sequence:(uint64_t)sequence {
    if (sequence != self.pendingActivationSequence ||
        self.pendingActivationAck == nil) {
        return;
    }
    NSString *identity = self.pendingActivationIdentity;
    MFPlatformQuickReplyClientAcknowledgement ack =
        self.pendingActivationAck;
    UINavigationController *globalDockNavigation =
        self.pendingGlobalDockNavigation;
    self.pendingActivationIdentity = nil;
    self.pendingQQActivationPeerUIN = nil;
    self.pendingQQActivationChatType = -1;
    self.pendingActivationAck = nil;
    self.pendingGlobalDockNavigation = nil;
    if (success) {
        MFPlatformQuickReplySession *session =
            self.sessionsByIdentity[identity];
        session.unreadPublicationDirty |=
            !session.unreadStateKnown || session.hasUnread;
        session.unreadStateKnown = YES;
        session.hasUnread = NO;
        if (![self.platformIdentifier isEqualToString:@"qq"]) {
            self.selectedIdentity = identity;
        }
        [self publishSessions];
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
            (int64_t)(0.80 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf scheduleUnreadDiagnosticForSource:
                @"activation-settled"];
        });
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=activation-settled platform=%@ targetPresent=1 settledIdentityPresent=%d matched=%d identityLogged=0 reason=%@",
          self.platformIdentifier, success, success, reason);
    if ([self.platformIdentifier isEqualToString:@"douyin"]) {
        self.douyinAdapter.douyinGlobalRouteInvocationInFlight = NO;
        [self.douyinAdapter finishDouyinReturnTransactionForSuccess:success];
    }
    [[MFGlobalDockActivationCoordinator sharedCoordinator]
        completeNavigationActivationForSurface:globalDockNavigation
                                      accepted:success];
    ack(success, reason);
}

- (void)rememberServerHandleMappings:(NSArray<NSDictionary<NSString *, id> *> *)mappings {
    NSMutableDictionary<NSString *, NSString *> *next =
        [NSMutableDictionary dictionaryWithCapacity:mappings.count];
    for (NSDictionary<NSString *, id> *mapping in mappings) {
        if (![mapping isKindOfClass:NSDictionary.class]) continue;
        NSString *recordID = mapping[@"clientRecordID"];
        NSString *handle = mapping[@"opaqueHandle"];
        if ([recordID isKindOfClass:NSString.class] && recordID.length == 36 &&
            [handle isKindOfClass:NSString.class] && handle.length == 36) {
            next[handle] = recordID;
        }
    }
    self.recordIDsByServerHandle = next;
}

// The session SpringBoard means by `opaqueHandle`. The confirmed handle map is
// adopted only after a publication whose inventory did not move meanwhile; a
// notification that arrives during that window still names a live record.
- (nullable MFPlatformQuickReplySession *)sessionForServerHandle:(NSString *)opaqueHandle {
    MFPlatformQuickReplySession *session = self.sessionsByHandle[opaqueHandle];
    if (session != nil && self.sessionsByIdentity[session.identity] == session &&
        [session.opaqueHandle isEqualToString:opaqueHandle]) {
        return session;
    }
    NSString *recordID = self.recordIDsByServerHandle[opaqueHandle];
    if (recordID.length != 36) {
        return nil;
    }
    MFPlatformQuickReplySession *live = nil;
    for (MFPlatformQuickReplySession *candidate in self.sessionsByIdentity.allValues) {
        if ([candidate.clientRecordID isEqualToString:recordID]) {
            if (live != nil) return nil;
            live = candidate;
        }
    }
    if (live == nil || self.sessionsByIdentity[live.identity] != live) {
        return nil;
    }
    MFPlatformQuickReplySession *holder = self.sessionsByHandle[opaqueHandle];
    if (holder != nil && holder != live) {
        [self.sessionsByHandle removeObjectForKey:opaqueHandle];
    }
    if (live.opaqueHandle.length > 0 && ![live.opaqueHandle isEqualToString:opaqueHandle] &&
        self.sessionsByHandle[live.opaqueHandle] == live) {
        [self.sessionsByHandle removeObjectForKey:live.opaqueHandle];
    }
    live.opaqueHandle = opaqueHandle;
    self.sessionsByHandle[opaqueHandle] = live;
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=activation-handle-recovered platform=%@ confirmedMapStale=1 identityLogged=0",
          self.platformIdentifier);
    return live;
}

- (void)activateOpaqueHandle:(NSString *)opaqueHandle
                  completion:(MFPlatformQuickReplyClientAcknowledgement)ack {
    [self activateOpaqueHandle:opaqueHandle attempt:0 completion:ack];
}

// Every "not-ready" below is answered before any route runs: a Scene still
// becoming foreground or a route surface still loading. Look again for a short
// while instead of failing the notification the user just pulled down.
static NSTimeInterval const MFObservedActivationReadyRetryInterval = 0.1;
static NSUInteger const MFObservedActivationReadyMaximumRetries = 15;

- (void)activateOpaqueHandle:(NSString *)opaqueHandle
                     attempt:(NSUInteger)attempt
                  completion:(MFPlatformQuickReplyClientAcknowledgement)finalAck {
    if (finalAck == nil) {
        return;
    }
    __block BOOL answered = NO;
    __weak typeof(self) weakSelf = self;
    MFPlatformQuickReplyClientAcknowledgement ack = ^(BOOL success, NSString *reason) {
        if (answered) {
            return;
        }
        answered = YES;
        if (!success && [reason isEqualToString:@"not-ready"] &&
            attempt < MFObservedActivationReadyMaximumRetries) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                (int64_t)(MFObservedActivationReadyRetryInterval * NSEC_PER_SEC)),
                dispatch_get_main_queue(), ^{
                [weakSelf activateOpaqueHandle:opaqueHandle
                                       attempt:attempt + 1
                                    completion:finalAck];
            });
            return;
        }
        if (attempt > 0) {
            MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=activation-ready-wait attempts=%lu success=%d reason=%@ identityLogged=0",
                  (unsigned long)attempt, success, reason ?: @"");
        }
        finalAck(success, reason);
    };
    MFPlatformQuickReplySession *session =
        [self sessionForServerHandle:opaqueHandle];
    if (session == nil || ack == nil ||
        self.sessionsByIdentity[session.identity] != session ||
        ![session.opaqueHandle isEqualToString:opaqueHandle]) {
        if (ack != nil) {
            ack(NO, @"unknown-session");
        }
        return;
    }
    UINavigationController *globalDockNavigation = nil;
    if ([self.platformIdentifier isEqualToString:@"qq"]) {
        UIViewController *listController =
            self.latestQQRecentController ?: session.listController;
        UINavigationController *navigation =
            listController.navigationController;
        UIWindow *tabWindow =
            navigation.tabBarController.viewIfLoaded.window;
        UIWindow *navigationWindow = navigation.viewIfLoaded.window;
        UIWindow *routeWindow = tabWindow ?: navigationWindow;
        BOOL foregroundSceneReady =
            UIApplication.sharedApplication.applicationState ==
                UIApplicationStateActive &&
            routeWindow != nil && routeWindow.windowScene != nil &&
            routeWindow.windowScene.activationState ==
                UISceneActivationStateForegroundActive;
        if (!foregroundSceneReady) {
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-production-route-rejected reason=foreground-not-ready route=qq-native-high-level tabWindowPresent=%d navigationWindowPresent=%d routeWindowPresent=%d systemActionExecuted=0 listSelectionInvoked=0 rootResetInvoked=0 identityLogged=0",
                  tabWindow != nil, navigationWindow != nil,
                  routeWindow != nil);
            ack(NO, @"not-ready");
            return;
        }
        MFGlobalDockActivationCoordinator *globalCoordinator =
            [MFGlobalDockActivationCoordinator sharedCoordinator];
        // QQ opens "My Computer" on the tab the user is on and never switches
        // tabs (device trial, 2026-11-20). Preparing the route context would
        // remember the other tab as one to return to, so from another tab
        // the request is refused instead.
        BOOL opensOnVisibleTab =
            session.qqAvatarChatType == MFQQDataLineChatType;
        if (![globalCoordinator isNavigationSurfaceReady:navigation]) {
            if (opensOnVisibleTab ||
                ![globalCoordinator prepareNativeRouteContextForSurface:
                    navigation]) {
                ack(NO, @"not-ready");
                return;
            }
        }
        if (self.pendingActivationAck != nil) {
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-production-route-rejected reason=request-in-flight route=qq-native-high-level systemActionExecuted=0 listSelectionInvoked=0 rootResetInvoked=0 identityLogged=0");
            ack(NO, @"request-in-flight");
            return;
        }
        NSString *peerUIN = [session.qqAvatarPeerUIN copy];
        BOOL c2cRouteRequested = session.qqAvatarChatType == 1;
        BOOL groupRouteRequested = session.qqAvatarChatType == 2;
        BOOL dataLineRouteRequested =
            session.qqAvatarChatType == MFQQDataLineChatType;
        BOOL sessionRouteReady =
            session.qqDisplayInventoryRevision ==
                self.qqAdapter.qqDisplayInventoryRevision &&
            session.qqAvatarBindingKnown &&
            (c2cRouteRequested || groupRouteRequested ||
             dataLineRouteRequested) &&
            peerUIN.length > 0;
        Class routeClass = Nil;
        SEL routeSelector = NULL;
        IMP routeImplementation = NULL;
        BOOL providerReady = c2cRouteRequested ?
            MFObservedQQCommonUtilRouteContract(
                &routeClass, &routeSelector, &routeImplementation) :
            (groupRouteRequested ?
                MFObservedQQGroupProductionRouteContract(
                    &routeClass, &routeSelector, &routeImplementation) :
                (dataLineRouteRequested &&
                 MFObservedQQDataLineRouteContract(NULL, NULL, NULL)));
        NSString *routeProvider = c2cRouteRequested ?
            @"provider=commonutil-c2c" :
            (groupRouteRequested ? @"provider=groupremote-group" :
                (dataLineRouteRequested ?
                    @"provider=datalinemgr-mycomputer" : @"provider=none"));
        BOOL routeReady = sessionRouteReady && providerReady;
        MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-production-route-preflight route=qq-native-high-level %@ chatType=%d c2cRouteRequested=%d groupRouteRequested=%d sessionRouteReady=%d providerReady=%d routeReady=%d navigationPresent=%d surfaceReady=1 bodyProvided=0 userInfoProvided=0 systemActionExecuted=0 listSelectionInvoked=0 rootResetInvoked=0 identityLogged=0",
              routeProvider, session.qqAvatarChatType,
              c2cRouteRequested, groupRouteRequested,
              sessionRouteReady, providerReady, routeReady,
              navigation != nil);
        if (!routeReady) {
            ack(NO, @"not-ready");
            return;
        }
        UIViewController *currentController = MFObservedCurrentVisibleController();
        NSString *currentPeerUIN = nil;
        int currentChatType = -1;
        BOOL alreadyCurrent = MFObservedQQChatControllerIsCurrentVisible(currentController) &&
            MFObservedQQControllerRouteValues(currentController, NULL,
                &currentPeerUIN, &currentChatType) &&
            currentChatType == session.qqAvatarChatType &&
            [currentPeerUIN isEqualToString:peerUIN];
        if (alreadyCurrent) {
            // Confirm on the App main thread for this exact command, without
            // navigating to a duplicate chat or relying on published selection.
            [self beginPendingActivationForSession:session completion:ack
                                 navigationSurface:navigation];
            [self completePendingActivationWithIdentity:nil controller:currentController];
            return;
        }
        globalDockNavigation = navigation;
        [globalCoordinator beginNavigationActivationForSurface:navigation];
        [self beginPendingActivationForSession:session
                                    completion:ack
                             navigationSurface:navigation];
        uint64_t expectedSequence = self.pendingActivationSequence;
        BOOL routeInvoked = YES;
        @try {
            if (c2cRouteRequested) {
                ((void (*)(Class, SEL, id, uint64_t))(void *)
                    routeImplementation)(routeClass, routeSelector, peerUIN, 0);
            } else if (dataLineRouteRequested) {
                // For "My Computer" the route value is its UID.
                routeInvoked = MFObservedQQInvokeDataLineRoute(peerUIN);
            } else {
                ((MFQQGroupHighLevelRouteIMP)(void *)routeImplementation)(
                    routeClass, routeSelector, peerUIN, 0, NO, nil, nil);
            }
            MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-production-route-invoked route=qq-native-high-level %@ chatType=%d c2cRouteRequested=%d groupRouteRequested=%d pendingQQRouteKeyReady=1 bodyProvided=0 userInfoProvided=0 systemActionExecuted=1 listSelectionInvoked=0 rootResetInvoked=0 identityLogged=0",
                  routeProvider, session.qqAvatarChatType,
                  c2cRouteRequested, groupRouteRequested);
        } @catch (__unused NSException *exception) {
            routeInvoked = NO;
        }
        if (!routeInvoked) {
            if (self.pendingActivationSequence == expectedSequence &&
                self.pendingActivationAck != nil) {
                [self finishPendingActivationSuccess:NO
                                               reason:@"native-failed"
                                             sequence:expectedSequence];
            } else {
                [globalCoordinator
                    completeNavigationActivationForSurface:navigation
                                                  accepted:NO];
                ack(NO, @"native-failed");
            }
        }
        return;
    } else {
        if (self.pendingActivationAck != nil ||
            self.douyinAdapter.douyinGlobalRouteInvocationInFlight) {
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-global-route-rejected reason=request-in-flight route=unique-high-level systemActionExecuted=0 identityLogged=0 contentCaptured=0");
            ack(NO, @"request-in-flight");
            return;
        }
        UIViewController *currentController = MFObservedCurrentVisibleController();
        NSString *currentIdentity = MFObservedDouyinIdentityFromController(currentController);
        [self recordDouyinAvatarStateForSession:session phase:@"before-activation"];
        __weak typeof(self) weakAvatarObserver = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakAvatarObserver recordDouyinAvatarStateForSession:session phase:@"after-activation"];
        });
        BOOL alreadyCurrent = MFQuickReplyControllerIsOnCurrentVisibleSurface(currentController) &&
            currentIdentity.length > 0 && [currentIdentity isEqualToString:session.identity];
        if (alreadyCurrent) {
            // Confirm this command on the App main thread. Preserve the existing
            // return transaction: no new transfer/source transaction is created.
            [self beginPendingActivationForSession:session completion:ack
                                 navigationSurface:nil];
            [self completePendingActivationWithIdentity:currentIdentity controller:currentController];
            return;
        }
        MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-global-route-selected route=unique-high-level listNavigationInvoked=0 rowMaterialized=0 rootResetInvoked=0 identityLogged=0 contentCaptured=0");
            NSArray<NSString *> *identityParts =
                [session.identity componentsSeparatedByString:@"|"];
            NSString *conversationID = identityParts.count == 3 ?
                identityParts[1] : nil;
            UIViewController *visibleController =
                MFObservedCurrentVisibleController();
            UINavigationController *visibleNavigation =
                visibleController.navigationController;
            UIViewController *visibleNavigationTop =
                visibleNavigation.topViewController;
            BOOL sourceNormalizedToNavigationTop =
                visibleNavigationTop != nil &&
                MFObservedControllerContainsDescendant(
                    visibleNavigationTop, visibleController);
            UIViewController *fromController =
                sourceNormalizedToNavigationTop ?
                    visibleNavigationTop : visibleController;
            Class transferClass = NSClassFromString(
                MFObservedDouyinHighLevelTransferClass);
            Class transferMetaClass = object_getClass(transferClass);
            SEL transferSelector = NSSelectorFromString(
                @"transferToMessageVCWithConversationID:conversationType:fromVC:extension:completion:");
            IMP transferImplementation = NULL;
            Class modelClass = NSClassFromString(
                MFObservedDouyinChatModelClass);
            BOOL routeModelConverted = NO;
            id routeModel = [self.douyinAdapter douyinRouteModelForSession:session
                                                  converted:
                                                      &routeModelConverted];
            BOOL routeFromIM = NO;
            BOOL routeFromIMKnown = MFObservedInvokeBoolGetter(
                routeModel, modelClass, @"isFromIMSDK", @"AwemeCore",
                MFObservedDouyinIsFromIMSDKOffset, &routeFromIM);
            int64_t routeModelType = 0;
            BOOL routeModelTypeKnown = MFObservedInvokeSignedIntegerGetter(
                routeModel, modelClass, @"type", "q16@0:8", @"AwemeCore",
                MFObservedDouyinModelTypeOffset, &routeModelType);
            int64_t routeServiceType = 0;
            BOOL routeServiceTypeKnown =
                MFObservedInvokeSignedIntegerGetter(
                    routeModel, modelClass, @"serviceType", "q16@0:8",
                    @"AwemeCore", MFObservedDouyinServiceTypeOffset,
                    &routeServiceType);
            if (routeModel != nil && routeFromIMKnown && routeFromIM) {
                uint64_t transferType = 0;
                int64_t verifiedModelType = 0;
                int64_t verifiedServiceType = 0;
                BOOL transferTypeKnown =
                    MFObservedDouyinTransferTypeFromModel(
                        routeModel, session.conversationType,
                        &transferType, &verifiedModelType,
                        &verifiedServiceType);
                if (transferTypeKnown) {
                    session.douyinRouteEligibilityVerified = YES;
                    session.douyinTransferTypeKnown = YES;
                    session.douyinTransferType = transferType;
                    session.douyinModelType = verifiedModelType;
                    session.douyinServiceType = verifiedServiceType;
                }
            }
            BOOL cachedEvidenceUsed = routeModel == nil &&
                session.douyinRouteEligibilityVerified &&
                session.douyinTransferTypeKnown;
            BOOL routeEligibilityKnown = routeModel != nil ?
                routeFromIMKnown :
                session.douyinRouteEligibilityVerified;
            BOOL routeEligible = routeModel != nil ?
                (routeFromIMKnown && routeFromIM &&
                 session.douyinTransferTypeKnown) : cachedEvidenceUsed;
            if (routeModel == nil && cachedEvidenceUsed) {
                routeModelType = session.douyinModelType;
                routeServiceType = session.douyinServiceType;
                routeModelTypeKnown = YES;
                routeServiceTypeKnown = YES;
            }
            uint64_t transferConversationType =
                session.douyinTransferType;
            BOOL transferReady =
                MFQuickReplyIdentityComponentIsValid(conversationID, 12) &&
                session.douyinTransferTypeKnown &&
                transferConversationType <= 1 && routeEligible &&
                fromController != nil && transferClass != Nil &&
                transferMetaClass != Nil && MFObservedMethodContract(
                    transferMetaClass, transferSelector,
                    "v56@0:8@16Q24@32@40@?48", @"AwemeCore",
                    MFObservedDouyinHighLevelTransferOffset,
                    &transferImplementation);
            MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-high-level-preflight ready=%d originalConversationType=%llu transferTypeKnown=%d transferType=%llu transferMapping=tim-1-2_to_native-0-1 cachedEvidenceUsed=%d fromControllerPresent=%d sourceNormalizedToNavigationTop=%d route=high-level-transfer routeModelPresent=%d routeModelConverted=%d routeEligibilityKnown=%d routeEligible=%d fromIMKnown=%d fromIM=%d modelTypeKnown=%d modelType=%lld serviceTypeKnown=%d serviceType=%lld identityLogged=0",
                  transferReady,
                  (unsigned long long)session.conversationType,
                  session.douyinTransferTypeKnown,
                  (unsigned long long)transferConversationType,
                  cachedEvidenceUsed,
                  fromController != nil,
                  sourceNormalizedToNavigationTop,
                  routeModel != nil,
                  routeModelConverted,
                  routeEligibilityKnown,
                  routeEligible,
                  routeFromIMKnown,
                  routeFromIM,
                  routeModelTypeKnown,
                  (long long)routeModelType,
                  routeServiceTypeKnown,
                  (long long)routeServiceType);
            if (!transferReady) {
                ack(NO, @"not-ready");
                return;
            }
            uint64_t expectedSequence = self.pendingActivationSequence + 1;
            __weak typeof(self) weakSelf = self;
            void (^routeCompletion)(id) = ^(id firstArgument) {
                BOOL errorObject = [firstArgument isKindOfClass:NSError.class];
                NSError *error = errorObject ? firstArgument : nil;
                BOOL failed = firstArgument != nil;
                NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-high-level-completion firstArgumentPresent=%d firstArgumentClass=%@ isNSError=%d errorCode=%lld errorDomainPresent=%d failed=%d immediateNegativeAck=%d errorDescriptionLogged=0 errorDomainLogged=0 identityLogged=0 contentCaptured=0",
                      firstArgument != nil,
                      firstArgument == nil ? @"" :
                          NSStringFromClass([firstArgument class]),
                      errorObject,
                      (long long)error.code,
                      error.domain.length > 0,
                      failed,
                      failed);
                if (failed) {
                    dispatch_async(dispatch_get_main_queue(), ^{
                        typeof(self) strongSelf = weakSelf;
                        if (strongSelf.pendingActivationSequence ==
                                expectedSequence &&
                            strongSelf.pendingActivationAck != nil) {
                            [strongSelf finishPendingActivationSuccess:NO
                                reason:@"native-failed"
                                sequence:expectedSequence];
                        }
                    });
                }
            };
            UIViewController *previousDockDestination =
                self.douyinAdapter.douyinLastDockDestinationController;
            BOOL continuingDockTransaction = previousDockDestination != nil &&
                previousDockDestination == fromController &&
                self.douyinAdapter.douyinReturnOriginController != nil;
            if (!continuingDockTransaction) {
                self.douyinAdapter.douyinReturnOriginController = fromController;
            }
            UINavigationController *sourceNavigation =
                fromController.navigationController;
            NSArray<UIViewController *> *sourceStack =
                sourceNavigation.viewControllers;
            self.douyinAdapter.douyinReturnDiagnosticSequence += 1;
            self.pendingDouyinReturnDiagnostic = YES;
            self.pendingDouyinTransferSourceController = fromController;
            self.pendingDouyinPreviousDestinationController =
                previousDockDestination;
            self.pendingDouyinSettledController = nil;
            self.pendingDouyinSourceNavigation = sourceNavigation;
            self.pendingDouyinSourceStackCount = sourceStack.count;
            MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-return-before-transfer sequence=%llu sourceClass=%@ sourceNavigationPresent=%d stackCount=%lu sourceIsTop=%d previousDestinationPresent=%d previousDestinationIsSource=%d previousDestinationInStack=%d originPresent=%d originIsSource=%d originInStack=%d continuingDockTransaction=%d sourcePresentingPresent=%d sourcePresentedPresent=%d returnStructureOnly=1 navigationMutated=0 identityLogged=0 contentCaptured=0",
                  (unsigned long long)self.douyinAdapter.douyinReturnDiagnosticSequence,
                  NSStringFromClass(fromController.class) ?: @"",
                  sourceNavigation != nil,
                  (unsigned long)sourceStack.count,
                  sourceNavigation.topViewController == fromController,
                  previousDockDestination != nil,
                  previousDockDestination == fromController,
                  previousDockDestination != nil &&
                      [sourceStack containsObject:previousDockDestination],
                  self.douyinAdapter.douyinReturnOriginController != nil,
                  self.douyinAdapter.douyinReturnOriginController == fromController,
                  self.douyinAdapter.douyinReturnOriginController != nil &&
                      [sourceStack containsObject:
                          self.douyinAdapter.douyinReturnOriginController],
                  continuingDockTransaction,
                  fromController.presentingViewController != nil,
                  fromController.presentedViewController != nil);
            self.douyinAdapter.douyinGlobalRouteInvocationInFlight = YES;
            @try {
                ((void (*)(id, SEL, id, uint64_t, id, id, id))(void *)
                    transferImplementation)(
                        transferClass, transferSelector, conversationID,
                        transferConversationType, fromController, nil,
                        routeCompletion);
                MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-route-invoked route=high-level-transfer nativeOrderKnown=%d nativeOrder=%lu avatarPlaceholder=%d completionAttached=1 identityLogged=0",
                      session.nativeOrderKnown,
                      (unsigned long)session.nativeOrder,
                      session.avatarIsPlaceholder);
            } @catch (__unused NSException *exception) {
                self.douyinAdapter.douyinGlobalRouteInvocationInFlight = NO;
                [self.douyinAdapter finishDouyinReturnTransactionForSuccess:NO];
                ack(NO, @"native-failed");
                return;
            }
    }
    [self beginPendingActivationForSession:session
                                completion:ack
                         navigationSurface:globalDockNavigation];
}
