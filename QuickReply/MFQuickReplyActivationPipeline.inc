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
    self.pendingActivationIdentity = [session.identity copy];
    self.pendingActivationAck = [ack copy];
    self.pendingGlobalDockNavigation = navigationSurface;
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=activation-pending platform=%@ deadlineMilliseconds=2000 identityLogged=0",
          self.platformIdentifier);
    if (superseded != nil) {
        [[MFGlobalDockActivationCoordinator sharedCoordinator]
            completeNavigationActivationForSurface:supersededNavigation
                                          accepted:NO];
        superseded(NO, @"superseded");
    }
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf.pendingActivationSequence != sequence) {
            return;
        }
        for (UIViewController *controller in
                MFObservedContainedControllers()) {
            NSString *identity =
                [strongSelf.platformIdentifier isEqualToString:@"qq"] ?
                    MFObservedQQIdentityFromController(controller) :
                    MFObservedDouyinIdentityFromController(controller);
            [strongSelf completePendingActivationWithIdentity:identity
                                                    controller:controller];
            if (strongSelf.pendingActivationSequence != sequence ||
                strongSelf.pendingActivationAck == nil) {
                break;
            }
        }
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFObservedActivationDeadlineSeconds * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil ||
            strongSelf.pendingActivationSequence != sequence ||
            strongSelf.pendingActivationAck == nil) {
            return;
        }
        for (UIViewController *controller in
                MFObservedContainedControllers()) {
            NSString *identity =
                [strongSelf.platformIdentifier isEqualToString:@"qq"] ?
                    MFObservedQQIdentityFromController(controller) :
                    MFObservedDouyinIdentityFromController(controller);
            [strongSelf completePendingActivationWithIdentity:identity
                                                    controller:controller];
            if (strongSelf.pendingActivationAck == nil) {
                return;
            }
        }
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=activation-deadline platform=%@ settledIdentityPresent=0 matched=0 identityLogged=0",
              strongSelf.platformIdentifier);
        [strongSelf finishPendingActivationSuccess:NO
                                             reason:@"settle-failed"
                                           sequence:sequence];
    });
}

- (void)completePendingActivationWithIdentity:(NSString *)identity
                                    controller:
        (UIViewController *)controller {
    if (self.pendingActivationAck == nil || identity.length == 0 ||
        ![identity isEqualToString:self.pendingActivationIdentity]) {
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
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-return-destination-bound identityControllerPresent=1 navigationPresent=%d topPresent=%d topRuntimeDepth=%lu exactChatTop=%d controllerContained=%d destinationBound=%d identityLogged=0 contentCaptured=0",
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
    self.pendingActivationAck = nil;
    self.pendingGlobalDockNavigation = nil;
    if (success) {
        MFPlatformQuickReplySession *session =
            self.sessionsByIdentity[identity];
        session.activationCount += 1;
        session.unreadStateKnown = YES;
        session.hasUnread = NO;
        self.selectedIdentity = identity;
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
        self.douyinGlobalRouteInvocationInFlight = NO;
        [self finishDouyinReturnTransactionForSuccess:success];
    }
    [[MFGlobalDockActivationCoordinator sharedCoordinator]
        completeNavigationActivationForSurface:globalDockNavigation
                                      accepted:success];
    ack(success, reason);
}

- (void)activateOpaqueHandle:(NSString *)opaqueHandle
                  completion:(MFPlatformQuickReplyClientAcknowledgement)ack {
    MFPlatformQuickReplySession *session =
        self.sessionsByHandle[opaqueHandle];
    if (session == nil || ack == nil) {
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
        MFGlobalDockActivationCoordinator *globalCoordinator =
            [MFGlobalDockActivationCoordinator sharedCoordinator];
        if (![globalCoordinator isNavigationSurfaceReady:navigation]) {
            NSString *handleCopy = [opaqueHandle copy];
            MFPlatformQuickReplyClientAcknowledgement ackCopy = [ack copy];
            __weak typeof(self) weakSelf = self;
            [globalCoordinator prepareNavigationSurface:navigation
                completion:^(BOOL ready, NSString *reasonCode) {
                typeof(self) strongSelf = weakSelf;
                if (strongSelf == nil || !ready) {
                    if (ready) {
                        [globalCoordinator
                            completeNavigationActivationForSurface:navigation
                                                          accepted:NO];
                    }
                    ackCopy(NO, ready ? @"adapter-deallocated" : reasonCode);
                    return;
                }
                [strongSelf activateOpaqueHandle:handleCopy
                    completion:^(BOOL accepted, NSString *reason) {
                    [globalCoordinator
                        completeNavigationActivationForSurface:navigation
                                                      accepted:accepted];
                    ackCopy(accepted, reason);
                }];
            }];
            return;
        }
        NSArray<UIViewController *> *stack = navigation.viewControllers;
        UIViewController *root = stack.firstObject;
        Class listClass = NSClassFromString(
            MFObservedQQRecentControllerClass);
        Class chatClass = NSClassFromString(MFObservedQQControllerOwner);
        BOOL rootMatched = navigation != nil && listClass != Nil &&
            root == listController &&
            [root isKindOfClass:listClass];
        BOOL stackAtRoot = rootMatched && stack.count == 1 &&
            navigation.topViewController == root;
        BOOL stackAtChat = rootMatched && stack.count == 2 &&
            chatClass != Nil &&
            [navigation.topViewController isKindOfClass:chatClass];
        BOOL connectorReady = MFObservedOriginalQQCollectionSelect != NULL &&
            MFObservedQQCollectionSelectAdmission;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-activation-preflight navigationPresent=%d rootMatched=%d stackCount=%lu stackAtRoot=%d stackAtChat=%d connectorReady=%d identityLogged=0",
              navigation != nil,
              rootMatched,
              (unsigned long)stack.count,
              stackAtRoot,
              stackAtChat,
              connectorReady);
        if (!rootMatched || (!stackAtRoot && !stackAtChat) ||
            !connectorReady) {
            ack(NO, @"not-ready");
            return;
        }
        if (stackAtChat) {
            UIViewController *previousTop = navigation.topViewController;
            __block NSArray<UIViewController *> *popped = nil;
            [UIView performWithoutAnimation:^{
                popped = [navigation popToRootViewControllerAnimated:NO];
                [navigation.view layoutIfNeeded];
            }];
            stack = navigation.viewControllers;
            BOOL resetAccepted = stack.count == 1 &&
                stack.firstObject == root &&
                navigation.topViewController == root &&
                [popped containsObject:previousTop];
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-root-reset attempted=1 poppedCount=%lu accepted=%d identityLogged=0",
                  (unsigned long)popped.count,
                  resetAccepted);
            if (!resetAccepted) {
                ack(NO, @"native-failed");
                return;
            }
        } else {
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-root-reset attempted=0 poppedCount=0 accepted=1 identityLogged=0");
        }
        id part = nil;
        NSArray *contacts = nil;
        NSDictionary *indexMap = nil;
        UICollectionView *collection = nil;
        if (![self qqListContextFromController:listController
                                          part:&part
                                      contacts:&contacts
                                      indexMap:&indexMap
                                    collection:&collection]) {
            ack(NO, @"not-ready");
            return;
        }
        id targetContact = nil;
        NSIndexPath *targetIndexPath = nil;
        NSUInteger matchCount = 0;
        NSUInteger mapValueKind = 0;
        for (id contact in contacts) {
            NSString *identity =
                MFObservedQQIdentityFromCurrentContact(contact);
            if (![identity isEqualToString:session.identity]) {
                continue;
            }
            NSIndexPath *candidate = [self qqIndexPathForContact:contact
                                                        contacts:contacts
                                                        indexMap:indexMap
                                                      collection:collection
                                                    mapValueKind:&mapValueKind];
            if (candidate == nil) {
                continue;
            }
            matchCount += 1;
            targetContact = contact;
            targetIndexPath = candidate;
        }
        UIWindow *listWindow = listController.viewIfLoaded.window;
        BOOL surfaceReady = matchCount == 1 && targetContact != nil &&
            targetIndexPath != nil && collection.window != nil &&
            collection.window == listWindow &&
            listWindow.windowScene != nil;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-row-resolved rawCount=%lu matchCount=%lu found=%d mapValueKind=%lu surfaceReady=%d identityLogged=0",
              (unsigned long)contacts.count,
              (unsigned long)matchCount,
              targetIndexPath != nil,
              (unsigned long)mapValueKind,
              surfaceReady);
        if (!surfaceReady) {
            ack(NO, @"not-ready");
            return;
        }
        session.nativeAnchor = targetContact;
        session.connectorAnchor = part;
        session.listController = listController;
        session.listIndexPath = targetIndexPath;
        globalDockNavigation = navigation;
        id delegate = collection.delegate;
        [globalCoordinator beginNavigationActivationForSurface:navigation];
        @try {
            [self observeQQCollectionSelection:collection
                                      indexPath:targetIndexPath];
            MFObservedOriginalQQCollectionSelect(delegate,
                NSSelectorFromString(
                    @"collectionView:didSelectItemAtIndexPath:"),
                collection, targetIndexPath);
        } @catch (__unused NSException *exception) {
            [globalCoordinator completeNavigationActivationForSurface:
                navigation accepted:NO];
            ack(NO, @"native-failed");
            return;
        }
    } else {
        if (self.pendingActivationAck != nil ||
            self.douyinGlobalRouteInvocationInFlight) {
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-global-route-rejected reason=request-in-flight route=unique-high-level systemActionExecuted=0 identityLogged=0 contentCaptured=0");
            ack(NO, @"request-in-flight");
            return;
        }
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-global-route-selected route=unique-high-level listNavigationInvoked=0 rowMaterialized=0 rootResetInvoked=0 identityLogged=0 contentCaptured=0");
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
            id routeModel = [self douyinRouteModelForSession:session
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
                MFObservedIdentityComponent(conversationID, 12) &&
                session.douyinTransferTypeKnown &&
                transferConversationType <= 1 && routeEligible &&
                fromController != nil && transferClass != Nil &&
                transferMetaClass != Nil && MFObservedMethodContract(
                    transferMetaClass, transferSelector,
                    "v56@0:8@16Q24@32@40@?48", @"AwemeCore",
                    MFObservedDouyinHighLevelTransferOffset,
                    &transferImplementation);
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-high-level-preflight ready=%d originalConversationType=%llu transferTypeKnown=%d transferType=%llu transferMapping=tim-1-2_to_native-0-1 cachedEvidenceUsed=%d fromControllerPresent=%d sourceNormalizedToNavigationTop=%d route=high-level-transfer routeModelPresent=%d routeModelConverted=%d routeEligibilityKnown=%d routeEligible=%d fromIMKnown=%d fromIM=%d modelTypeKnown=%d modelType=%lld serviceTypeKnown=%d serviceType=%lld identityLogged=0",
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
                self.douyinLastDockDestinationController;
            BOOL continuingDockTransaction = previousDockDestination != nil &&
                previousDockDestination == fromController &&
                self.douyinReturnOriginController != nil;
            if (!continuingDockTransaction) {
                self.douyinReturnOriginController = fromController;
            }
            UINavigationController *sourceNavigation =
                fromController.navigationController;
            NSArray<UIViewController *> *sourceStack =
                sourceNavigation.viewControllers;
            self.douyinReturnDiagnosticSequence += 1;
            self.pendingDouyinReturnDiagnostic = YES;
            self.pendingDouyinTransferSourceController = fromController;
            self.pendingDouyinPreviousDestinationController =
                previousDockDestination;
            self.pendingDouyinSettledController = nil;
            self.pendingDouyinSourceNavigation = sourceNavigation;
            self.pendingDouyinSourceStackCount = sourceStack.count;
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-return-before-transfer sequence=%llu sourceClass=%@ sourceNavigationPresent=%d stackCount=%lu sourceIsTop=%d previousDestinationPresent=%d previousDestinationIsSource=%d previousDestinationInStack=%d originPresent=%d originIsSource=%d originInStack=%d continuingDockTransaction=%d sourcePresentingPresent=%d sourcePresentedPresent=%d returnStructureOnly=1 navigationMutated=0 identityLogged=0 contentCaptured=0",
                  (unsigned long long)self.douyinReturnDiagnosticSequence,
                  NSStringFromClass(fromController.class) ?: @"",
                  sourceNavigation != nil,
                  (unsigned long)sourceStack.count,
                  sourceNavigation.topViewController == fromController,
                  previousDockDestination != nil,
                  previousDockDestination == fromController,
                  previousDockDestination != nil &&
                      [sourceStack containsObject:previousDockDestination],
                  self.douyinReturnOriginController != nil,
                  self.douyinReturnOriginController == fromController,
                  self.douyinReturnOriginController != nil &&
                      [sourceStack containsObject:
                          self.douyinReturnOriginController],
                  continuingDockTransaction,
                  fromController.presentingViewController != nil,
                  fromController.presentedViewController != nil);
            self.douyinGlobalRouteInvocationInFlight = YES;
            @try {
                ((void (*)(id, SEL, id, uint64_t, id, id, id))(void *)
                    transferImplementation)(
                        transferClass, transferSelector, conversationID,
                        transferConversationType, fromController, nil,
                        routeCompletion);
                NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-route-invoked route=high-level-transfer nativeOrderKnown=%d nativeOrder=%lu avatarPlaceholder=%d completionAttached=1 identityLogged=0",
                      session.nativeOrderKnown,
                      (unsigned long)session.nativeOrder,
                      session.avatarIsPlaceholder);
            } @catch (__unused NSException *exception) {
                self.douyinGlobalRouteInvocationInFlight = NO;
                [self finishDouyinReturnTransactionForSuccess:NO];
                ack(NO, @"native-failed");
                return;
            }
    }
    [self beginPendingActivationForSession:session
                                completion:ack
                         navigationSurface:globalDockNavigation];
}
