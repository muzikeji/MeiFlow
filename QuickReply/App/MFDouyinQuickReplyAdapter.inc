- (void)emitDouyinReturnSurfaceForController:
        (UIViewController *)controller {
    if (![self.runtime.platformIdentifier isEqualToString:@"douyin"] ||
        controller == nil) {
        return;
    }
    Class chatClass = NSClassFromString(MFObservedDouyinMessageController);
    BOOL relevant = controller == self.runtime.douyinReturnOriginController ||
        controller == self.runtime.douyinLastTransferSourceController ||
        controller == self.runtime.douyinLastDockDestinationController ||
        (chatClass != Nil && [controller isKindOfClass:chatClass]);
    if (!relevant) {
        return;
    }
    UINavigationController *navigation = controller.navigationController;
    NSArray<UIViewController *> *stack = navigation.viewControllers;
    UIViewController *origin = self.runtime.douyinReturnOriginController;
    UIViewController *source = self.runtime.douyinLastTransferSourceController;
    UIViewController *destination =
        self.runtime.douyinLastDockDestinationController;
    MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-return-surface controllerClass=%@ navigationPresent=%d stackCount=%lu controllerIsTop=%d controllerIsOrigin=%d controllerIsLastSource=%d controllerIsLastDestination=%d originPresent=%d originInStack=%d lastSourcePresent=%d lastSourceInStack=%d lastDestinationPresent=%d lastDestinationInStack=%d presentingPresent=%d presentedPresent=%d returnStructureOnly=1 navigationMutated=0 identityLogged=0 contentCaptured=0",
          NSStringFromClass(controller.class) ?: @"",
          navigation != nil,
          (unsigned long)stack.count,
          navigation.topViewController == controller,
          controller == origin,
          controller == source,
          controller == destination,
          origin != nil,
          origin != nil && [stack containsObject:origin],
          source != nil,
          source != nil && [stack containsObject:source],
          destination != nil,
          destination != nil && [stack containsObject:destination],
          controller.presentingViewController != nil,
          controller.presentedViewController != nil);
    BOOL returnedToOrigin = origin != nil && controller == origin &&
        navigation.topViewController == origin &&
        (destination == nil || ![stack containsObject:destination]) &&
        self.runtime.pendingActivationAck == nil &&
        !self.runtime.pendingDouyinReturnDiagnostic &&
        self.runtime.pendingDouyinCompactionDestination == nil;
    if (returnedToOrigin) {
        self.runtime.douyinReturnOriginController = nil;
        self.runtime.douyinLastTransferSourceController = nil;
        self.runtime.douyinLastDockDestinationController = nil;
        MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-return-transaction-cleared originVisible=1 originIsTop=1 destinationInStack=0 pendingActivation=0 pendingCompaction=0 identityLogged=0 contentCaptured=0");
    }
}

- (void)finishDouyinReturnTransactionForSuccess:(BOOL)success {
    if (!self.runtime.pendingDouyinReturnDiagnostic) {
        return;
    }
    UIViewController *source = self.runtime.pendingDouyinTransferSourceController;
    UIViewController *previousDestination =
        self.runtime.pendingDouyinPreviousDestinationController;
    UIViewController *destination = self.runtime.pendingDouyinSettledController;
    UINavigationController *sourceNavigation =
        self.runtime.pendingDouyinSourceNavigation;
    UINavigationController *destinationNavigation =
        destination.navigationController;
    NSArray<UIViewController *> *destinationStack =
        destinationNavigation.viewControllers;
    NSUInteger previousIndex = previousDestination == nil ? NSNotFound :
        [destinationStack indexOfObjectIdenticalTo:previousDestination];
    NSUInteger destinationIndex = destination == nil ? NSNotFound :
        [destinationStack indexOfObjectIdenticalTo:destination];
    BOOL previousDirectlyBelow = previousIndex != NSNotFound &&
        destinationIndex != NSNotFound && previousIndex + 1 == destinationIndex;
    UIViewController *origin = self.runtime.douyinReturnOriginController;
    BOOL sameNavigation = sourceNavigation != nil &&
        sourceNavigation == destinationNavigation;
    BOOL destinationIsTop = destination != nil &&
        destinationNavigation.topViewController == destination;
    BOOL sourceStillInStack = source != nil &&
        [destinationStack containsObject:source];
    BOOL originInStack = origin != nil &&
        [destinationStack containsObject:origin];
    BOOL exactGrowth = self.runtime.pendingDouyinSourceStackCount >= 1 &&
        destinationStack.count == self.runtime.pendingDouyinSourceStackCount + 1;
    BOOL compactionAdmitted = success && sameNavigation && exactGrowth &&
        destinationIsTop && previousDestination != nil &&
        previousDestination == source && sourceStillInStack &&
        previousDirectlyBelow && originInStack &&
        origin != source && origin != destination;
    BOOL compactionScheduled = NO;
    if (compactionAdmitted) {
        self.runtime.pendingDouyinCompactionNavigation = destinationNavigation;
        self.runtime.pendingDouyinCompactionOrigin = origin;
        self.runtime.pendingDouyinCompactionPreviousDestination =
            previousDestination;
        self.runtime.pendingDouyinCompactionDestination = destination;
        self.runtime.pendingDouyinCompactionStackCount = destinationStack.count;
        self.runtime.pendingDouyinCompactionSequence =
            self.runtime.douyinReturnDiagnosticSequence;
        self.runtime.pendingDouyinCompactionEnqueued = NO;
        compactionScheduled = YES;
        uint64_t compactionSequence =
            self.runtime.pendingDouyinCompactionSequence;
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
            (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            if (strongSelf == nil ||
                strongSelf.runtime.pendingDouyinCompactionSequence !=
                    compactionSequence ||
                strongSelf.runtime.pendingDouyinCompactionDestination == nil) {
                return;
            }
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-return-compaction-timeout sequence=%llu destinationPresent=1 enqueued=%d navigationMutated=0 identityLogged=0 contentCaptured=0",
                  (unsigned long long)compactionSequence,
                  strongSelf.runtime.pendingDouyinCompactionEnqueued);
            strongSelf.runtime.pendingDouyinCompactionNavigation = nil;
            strongSelf.runtime.pendingDouyinCompactionOrigin = nil;
            strongSelf.runtime.pendingDouyinCompactionPreviousDestination = nil;
            strongSelf.runtime.pendingDouyinCompactionDestination = nil;
            strongSelf.runtime.pendingDouyinCompactionStackCount = 0;
            strongSelf.runtime.pendingDouyinCompactionSequence = 0;
            strongSelf.runtime.pendingDouyinCompactionEnqueued = NO;
        });
    }
    NSUInteger finalStackCount = destinationNavigation.viewControllers.count;
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-return-after-settled sequence=%llu success=%d sourcePresent=%d destinationPresent=%d previousDestinationPresent=%d sourceNavigationPresent=%d destinationNavigationPresent=%d sameNavigation=%d stackCountBefore=%lu stackCountAfter=%lu finalStackCount=%lu destinationIsTop=%d sourceStillInStack=%d previousDestinationStillInStack=%d previousDestinationDirectlyBelow=%d originPresent=%d originInStack=%d exactGrowth=%d compactionAdmitted=%d compactionScheduled=%d compactionAttempted=0 compactionAccepted=0 rollbackAttempted=0 sourcePresentedDestination=%d destinationPresentedBySource=%d navigationMutated=0 identityLogged=0 contentCaptured=0",
          (unsigned long long)self.runtime.douyinReturnDiagnosticSequence,
          success,
          source != nil,
          destination != nil,
          previousDestination != nil,
          sourceNavigation != nil,
          destinationNavigation != nil,
          sameNavigation,
          (unsigned long)self.runtime.pendingDouyinSourceStackCount,
          (unsigned long)destinationStack.count,
          (unsigned long)finalStackCount,
          destinationIsTop,
          sourceStillInStack,
          previousIndex != NSNotFound,
          previousDirectlyBelow,
          origin != nil,
          originInStack,
          exactGrowth,
          compactionAdmitted,
          compactionScheduled,
          source != nil && destination != nil &&
              source.presentedViewController == destination,
          source != nil && destination != nil &&
              destination.presentingViewController == source);
    if (success && destination != nil) {
        self.runtime.douyinLastTransferSourceController = source;
        self.runtime.douyinLastDockDestinationController = destination;
    }
    self.runtime.pendingDouyinReturnDiagnostic = NO;
    self.runtime.pendingDouyinTransferSourceController = nil;
    self.runtime.pendingDouyinPreviousDestinationController = nil;
    self.runtime.pendingDouyinSettledController = nil;
    self.runtime.pendingDouyinSourceNavigation = nil;
    self.runtime.pendingDouyinSourceStackCount = 0;
}

- (void)scheduleDouyinCompactionForAppearedController:
        (UIViewController *)controller {
    if (![self.runtime.platformIdentifier isEqualToString:@"douyin"] ||
        controller == nil || self.runtime.pendingDouyinCompactionEnqueued ||
        controller != self.runtime.pendingDouyinCompactionDestination) {
        return;
    }
    self.runtime.pendingDouyinCompactionEnqueued = YES;
    uint64_t sequence = self.runtime.pendingDouyinCompactionSequence;
    id<UIViewControllerTransitionCoordinator> transitionCoordinator =
        controller.transitionCoordinator;
    BOOL transitionAnimated = transitionCoordinator != nil &&
        transitionCoordinator.isAnimated;
    __weak typeof(self) weakSelf = self;
    void (^performCompaction)(void) = ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            UINavigationController *navigation =
                strongSelf.runtime.pendingDouyinCompactionNavigation;
            UIViewController *origin =
                strongSelf.runtime.pendingDouyinCompactionOrigin;
            UIViewController *previousDestination =
                strongSelf.runtime.pendingDouyinCompactionPreviousDestination;
            UIViewController *destination =
                strongSelf.runtime.pendingDouyinCompactionDestination;
            if (strongSelf == nil ||
                strongSelf.runtime.pendingDouyinCompactionSequence != sequence ||
                navigation == nil || origin == nil ||
                previousDestination == nil || destination == nil) {
                return;
            }
            NSArray<UIViewController *> *originalStack =
                navigation.viewControllers;
            NSUInteger previousIndex = [originalStack
                indexOfObjectIdenticalTo:previousDestination];
            NSUInteger destinationIndex = [originalStack
                indexOfObjectIdenticalTo:destination];
            NSUInteger originIndex = [originalStack
                indexOfObjectIdenticalTo:origin];
            BOOL exactStack = originalStack.count ==
                strongSelf.runtime.pendingDouyinCompactionStackCount;
            BOOL destinationIsTop = navigation.topViewController ==
                destination;
            BOOL previousDirectlyBelow = previousIndex != NSNotFound &&
                destinationIndex != NSNotFound &&
                previousIndex + 1 == destinationIndex;
            BOOL originPresent = originIndex != NSNotFound;
            BOOL admitted = exactStack && destinationIsTop &&
                previousDirectlyBelow && originPresent &&
                origin != previousDestination && origin != destination;
            BOOL attempted = NO;
            BOOL accepted = NO;
            BOOL rollbackAttempted = NO;
            BOOL exceptionCaught = NO;
            if (admitted) {
                NSMutableArray<UIViewController *> *compacted =
                    [originalStack mutableCopy];
                [compacted removeObjectAtIndex:previousIndex];
                attempted = YES;
                @try {
                    [UIView performWithoutAnimation:^{
                        [navigation setViewControllers:compacted animated:NO];
                        [navigation.view layoutIfNeeded];
                    }];
                    NSArray<UIViewController *> *settledStack =
                        navigation.viewControllers;
                    accepted = settledStack.count == compacted.count &&
                        navigation.topViewController == destination &&
                        [settledStack indexOfObjectIdenticalTo:
                            previousDestination] == NSNotFound &&
                        [settledStack indexOfObjectIdenticalTo:origin] !=
                            NSNotFound;
                    if (!accepted) {
                        rollbackAttempted = YES;
                        [navigation setViewControllers:originalStack
                                              animated:NO];
                    }
                } @catch (__unused NSException *exception) {
                    exceptionCaught = YES;
                    rollbackAttempted = YES;
                    @try {
                        [navigation setViewControllers:originalStack
                                              animated:NO];
                    } @catch (__unused NSException *rollbackException) {
                    }
                }
            }
            MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-return-compaction sequence=%llu viewDidAppear=1 nextMainTurn=1 transitionCoordinatorPresent=%d transitionAnimated=%d exactStack=%d destinationIsTop=%d previousDirectlyBelow=%d originPresent=%d admitted=%d attempted=%d accepted=%d rollbackAttempted=%d exceptionCaught=%d originalStackCount=%lu finalStackCount=%lu navigationMutated=%d identityLogged=0 contentCaptured=0",
                  (unsigned long long)sequence,
                  transitionCoordinator != nil,
                  transitionAnimated,
                  exactStack,
                  destinationIsTop,
                  previousDirectlyBelow,
                  originPresent,
                  admitted,
                  attempted,
                  accepted,
                  rollbackAttempted,
                  exceptionCaught,
                  (unsigned long)originalStack.count,
                  (unsigned long)navigation.viewControllers.count,
                  accepted);
            strongSelf.runtime.pendingDouyinCompactionNavigation = nil;
            strongSelf.runtime.pendingDouyinCompactionOrigin = nil;
            strongSelf.runtime.pendingDouyinCompactionPreviousDestination = nil;
            strongSelf.runtime.pendingDouyinCompactionDestination = nil;
            strongSelf.runtime.pendingDouyinCompactionStackCount = 0;
            strongSelf.runtime.pendingDouyinCompactionSequence = 0;
            strongSelf.runtime.pendingDouyinCompactionEnqueued = NO;
        });
    };
    if (transitionAnimated) {
        BOOL registered = [transitionCoordinator animateAlongsideTransition:nil
            completion:^(__unused id<UIViewControllerTransitionCoordinatorContext>
                context) {
            performCompaction();
        }];
        if (!registered) {
            performCompaction();
        }
    } else {
        performCompaction();
    }
}

- (void)observeControllerDidAppear:(UIViewController *)controller {
    if (!self.runtime.started || controller == nil) {
        return;
    }
    if ([self.runtime.platformIdentifier isEqualToString:@"douyin"] &&
        !self.runtime.douyinGlobalBootstrapComplete &&
        !self.runtime.douyinGlobalBootstrapScheduled) {
        [self scheduleDouyinGlobalBootstrapAttempt:0];
    }
    NSString *className = NSStringFromClass(controller.class);
    if ([self.runtime.platformIdentifier isEqualToString:@"qq"] &&
        !self.runtime.qqDiagnosticRecentListenerRegistered) {
        [self.runtime registerQQUnreadListenerIfPossible];
    }
    if ([self.runtime.platformIdentifier isEqualToString:@"douyin"]) {
        [self scheduleDouyinVisibleSelectionReconcile];
        [self scheduleDouyinCompactionForAppearedController:controller];
        [self emitDouyinReturnSurfaceForController:controller];
    }
    NSString *identity = nil;
    if ([self.runtime.platformIdentifier isEqualToString:@"qq"] &&
        [className isEqualToString:MFObservedQQRecentControllerClass]) {
        self.runtime.latestQQRecentController = controller;
        [self.runtime.qqAdapter emitQQListTopologyForController:controller];
        self.runtime.selectedIdentity = nil;
        [self.runtime.qqAdapter refreshQQInventoryFromController:controller attempt:0];
        MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-list-visible sessionCount=%lu inventoryScheduled=1 selectedCleared=1 identityLogged=0",
              (unsigned long)self.runtime.sessionsByIdentity.count);
        [[MFGlobalDockActivationCoordinator sharedCoordinator]
            restoreOriginIfNavigationReturnedToRoot:
                controller.navigationController];
        return;
    } else if ([self.runtime.platformIdentifier isEqualToString:@"qq"] &&
        ([className hasSuffix:@"C2CAIOChatViewController"] ||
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
    } else if ([self.runtime.platformIdentifier isEqualToString:@"qq"] &&
               [className isEqualToString:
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
            identity = nil;
        }
        self.runtime.pendingQQContact = nil;
        self.runtime.pendingAvatarData = nil;
    } else if ([self.runtime.platformIdentifier isEqualToString:@"douyin"] &&
               [className isEqualToString:
                    MFObservedDouyinMessageController]) {
        NSDictionary<NSString *, NSString *> *pageValues =
            MFObservedDouyinIdentityValuesFromController(controller);
        identity = pageValues == nil ? nil : [NSString stringWithFormat:
            @"douyin|%@|%@", pageValues[@"conversationID"],
            pageValues[@"shortID"]];
        if (identity.length > 0) {
            NSString *nativeListIdentity =
                self.runtime.pendingDouyinListIdentity;
            BOOL exactConversationID = [nativeListIdentity
                isEqualToString:pageValues[@"conversationID"]];
            BOOL exactShortID = [nativeListIdentity
                isEqualToString:pageValues[@"shortID"]];
            BOOL nativeContainsShortID = nativeListIdentity.length > 0 &&
                [nativeListIdentity containsString:pageValues[@"shortID"]];
            BOOL conversationContainsNative =
                nativeListIdentity.length >= 8 &&
                [pageValues[@"conversationID"]
                    containsString:nativeListIdentity];
            BOOL nativeListIdentityValidated = exactConversationID ||
                exactShortID || nativeContainsShortID ||
                conversationContainsNative;
            MFPlatformQuickReplySession *session = [self.runtime upsertIdentity:identity
                nickname:controller.title ?: @""
                avatarData:self.runtime.pendingAvatarData
                realAvatar:self.runtime.pendingAvatarData.length > 0];
            session.listController = self.runtime.latestDouyinListController;
            session.listIndexPath = self.runtime.pendingDouyinIndexPath;
            session.nativeListIdentity = nativeListIdentityValidated ?
                nativeListIdentity : nil;
            MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-selection-identity-validated nativePresent=%d nativeLength=%lu conversationLength=%lu shortLength=%lu exactConversationID=%d exactShortID=%d nativeContainsShortID=%d conversationContainsNative=%d accepted=%d identityLogged=0",
                  nativeListIdentity.length > 0,
                  (unsigned long)nativeListIdentity.length,
                  (unsigned long)[pageValues[@"conversationID"] length],
                  (unsigned long)[pageValues[@"shortID"] length],
                  exactConversationID,
                  exactShortID,
                  nativeContainsShortID,
                  conversationContainsNative,
                  nativeListIdentityValidated);
            self.runtime.pendingDouyinIndexPath = nil;
            self.runtime.pendingDouyinListIdentity = nil;
            self.runtime.pendingAvatarData = nil;
        }
    } else if ([self.runtime.platformIdentifier isEqualToString:@"douyin"] &&
               [className isEqualToString:
                    MFObservedDouyinListController]) {
        self.runtime.latestDouyinListController = controller;
        [self observeDouyinListDidUpdate:controller];
        return;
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
        if ([self.runtime.platformIdentifier isEqualToString:@"douyin"]) {
            [self.runtime completePendingActivationWithIdentity:identity
                                              controller:controller];
            if (![self.runtime.selectedIdentity isEqualToString:identity] ||
                observedSession.unreadPublicationDirty) {
                self.runtime.selectedIdentity = identity;
                [self.runtime publishSessions];
            }
        } else {
            self.runtime.selectedIdentity = identity;
            [self.runtime publishSessions];
            [self.runtime completePendingActivationWithIdentity:identity
                                              controller:controller];
        }
        MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=conversation-observed platform=%@ sessionCount=%lu selected=1 nativeAnchor=%d connectorAnchor=%d identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
              self.runtime.platformIdentifier,
              (unsigned long)self.runtime.sessionsByIdentity.count,
              self.runtime.sessionsByIdentity[identity].nativeAnchor != nil ||
                self.runtime.sessionsByIdentity[identity].listIndexPath != nil,
              self.runtime.sessionsByIdentity[identity].connectorAnchor != nil ||
                self.runtime.sessionsByIdentity[identity].listController != nil);
    }
}

- (void)enumerateDouyinListController:(UIViewController *)controller {
    Class owner = NSClassFromString(MFObservedDouyinListController);
    id chatList = MFObservedInvokeObjectGetter(
        controller, owner, @"chatList", @"AwemeCore",
        MFObservedDouyinChatListOffset);
    if (![chatList isKindOfClass:NSArray.class] ||
        [(NSArray *)chatList count] == 0 ||
        [(NSArray *)chatList count] > MFObservedMaximumSessions) {
        return;
    }
    UITableView *tableView = MFObservedTableViewInView(controller.viewIfLoaded);
    if (tableView == nil || tableView.numberOfSections != 1 ||
        [tableView numberOfRowsInSection:0] !=
            (NSInteger)[(NSArray *)chatList count]) {
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=list-enumeration-rejected platform=douyin tableShape=0 reported=%lu failClosed=1 identityLogged=0",
              (unsigned long)[(NSArray *)chatList count]);
        return;
    }
    NSUInteger reported = [(NSArray *)chatList count];
    NSUInteger localAvatarCount = 0;
    NSUInteger fullIdentityCount = 0;
    NSUInteger eligibleCount = 0;
    NSUInteger excludedCount = 0;
    NSUInteger eligibilityUnknownCount = 0;
    NSUInteger unresolvedCount = 0;
    NSUInteger duplicateCount = 0;
    NSUInteger avatarDirectSourceCount = 0;
    NSUInteger avatarPrimarySourceCount = 0;
    NSUInteger avatarSecondarySourceCount = 0;
    NSUInteger avatarIconSourceCount = 0;
    NSUInteger avatarCustomizedBlockCount = 0;
    NSUInteger avatarConversationIconCount = 0;
    NSUInteger avatarCustomizedOnlyCount = 0;
    NSUInteger avatarNoCandidateCount = 0;
    NSMutableDictionary<NSString *, NSNumber *> *noCandidateModelTypes =
        [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, NSNumber *> *noCandidateServiceTypes =
        [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, NSNumber *> *
        noCandidateConversationTypes = [NSMutableDictionary dictionary];
    NSMutableSet<NSString *> *currentIdentities = [NSMutableSet set];
    NSMutableArray<NSDictionary<NSString *, id> *> *candidates =
        [NSMutableArray arrayWithCapacity:reported];
    Class modelClass = NSClassFromString(MFObservedDouyinChatModelClass);
    for (NSUInteger index = 0; index < reported; index += 1) {
        id model = chatList[index];
        BOOL fromIMSDK = NO;
        BOOL eligibilityKnown = MFObservedInvokeBoolGetter(
            model, modelClass, @"isFromIMSDK", @"AwemeCore",
            MFObservedDouyinIsFromIMSDKOffset, &fromIMSDK);
        if (!eligibilityKnown) {
            eligibilityUnknownCount += 1;
            continue;
        }
        if (!fromIMSDK) {
            excludedCount += 1;
            continue;
        }
        eligibleCount += 1;
        NSDictionary *values = [self douyinIdentityValuesFromModel:model];
        BOOL avatarDirect = [values[@"avatarSourceDirect"] boolValue];
        BOOL avatarPrimary = [values[@"avatarSourcePrimary"] boolValue];
        BOOL avatarSecondary = [values[@"avatarSourceSecondary"] boolValue];
        BOOL avatarIcon = [values[@"avatarSourceIcon"] boolValue];
        BOOL avatarCustomized =
            [values[@"avatarSourceCustomizedBlock"] boolValue];
        BOOL avatarConversationIcon =
            [values[@"avatarSourceConversationIcon"] boolValue];
        NSArray<NSString *> *avatarURLs = [values[@"avatarURLs"]
            isKindOfClass:NSArray.class] ? values[@"avatarURLs"] : @[];
        avatarDirectSourceCount += avatarDirect;
        avatarPrimarySourceCount += avatarPrimary;
        avatarSecondarySourceCount += avatarSecondary;
        avatarIconSourceCount += avatarIcon;
        avatarCustomizedBlockCount += avatarCustomized;
        avatarConversationIconCount += avatarConversationIcon;
        avatarCustomizedOnlyCount += avatarCustomized &&
            avatarURLs.count == 0;
        avatarNoCandidateCount += avatarURLs.count == 0;
        if (avatarURLs.count == 0) {
            int64_t modelType = 0;
            BOOL modelTypeKnown = MFObservedInvokeSignedIntegerGetter(
                model, modelClass, @"type", "q16@0:8", @"AwemeCore",
                MFObservedDouyinModelTypeOffset, &modelType);
            int64_t serviceType = 0;
            BOOL serviceTypeKnown = MFObservedInvokeSignedIntegerGetter(
                model, modelClass, @"serviceType", "q16@0:8",
                @"AwemeCore", MFObservedDouyinServiceTypeOffset,
                &serviceType);
            NSNumber *conversationType = [values[@"conversationType"]
                isKindOfClass:NSNumber.class] ?
                    values[@"conversationType"] : nil;
            MFObservedIncrementNumericHistogram(
                noCandidateModelTypes, modelTypeKnown, modelType);
            MFObservedIncrementNumericHistogram(
                noCandidateServiceTypes, serviceTypeKnown, serviceType);
            MFObservedIncrementNumericHistogram(
                noCandidateConversationTypes, conversationType != nil,
                conversationType.longLongValue);
        }
        NSString *identity = values == nil ? nil :
            [NSString stringWithFormat:@"douyin|%@|%@",
                values[@"conversationID"], values[@"shortID"]];
        if (identity.length == 0) {
            unresolvedCount += 1;
            continue;
        }
        fullIdentityCount += 1;
        MFPlatformQuickReplySession *existingSession =
            self.runtime.sessionsByIdentity[identity];
        if ([currentIdentities containsObject:identity]) {
            duplicateCount += 1;
            continue;
        }
        [currentIdentities addObject:identity];
        NSIndexPath *indexPath = [NSIndexPath indexPathForRow:(NSInteger)index
                                                   inSection:0];
        UIImage *modelAvatarImage =
            MFObservedDouyinAvatarImageFromModel(model);
        localAvatarCount += modelAvatarImage != nil;
        BOOL needsAvatar = existingSession == nil ||
            existingSession.avatarIsPlaceholder;
        NSData *modelAvatar = needsAvatar ?
            MFQuickReplyNormalizedAvatarData(modelAvatarImage) : nil;
        NSData *avatarData = needsAvatar ? modelAvatar : nil;
        [candidates addObject:@{
            @"identity": identity,
            @"values": values ?: NSNull.null,
            @"existingSession": existingSession ?: NSNull.null,
            @"model": model,
            @"indexPath": indexPath,
            @"avatarData": avatarData ?: NSNull.null,
            @"avatarURLs": avatarURLs ?: @[]
        }];
    }
    BOOL complete = eligibleCount > 0 &&
        candidates.count == eligibleCount &&
        currentIdentities.count == eligibleCount &&
        eligibilityUnknownCount == 0 && unresolvedCount == 0 &&
        duplicateCount == 0 &&
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            isAdmittedForHookKind:
                MFPlatformQuickReplyHookKindDouyinSelection];
    MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=list-enumerated platform=douyin reported=%lu eligible=%lu excluded=%lu eligibilityUnknown=%lu accepted=%lu complete=%d fullIdentity=%lu unresolved=%lu duplicates=%lu modelAvatarCount=%lu exactSessionIdentifier=1 nativeEligibility=isFromIMSDK twoPhaseCommit=1 identityLogged=0 avatarBytesLogged=0",
          (unsigned long)reported,
          (unsigned long)eligibleCount,
          (unsigned long)excludedCount,
          (unsigned long)eligibilityUnknownCount,
          (unsigned long)candidates.count,
          complete,
          (unsigned long)fullIdentityCount,
          (unsigned long)unresolvedCount,
          (unsigned long)duplicateCount,
          (unsigned long)localAvatarCount);
    MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-avatar-source-summary reported=%lu eligible=%lu direct=%lu primary=%lu secondary=%lu icon=%lu conversationIcon=%lu customizedBlock=%lu customizedOnly=%lu noCandidate=%lu URLLogged=0 identityLogged=0 avatarBytesLogged=0",
          (unsigned long)reported,
          (unsigned long)eligibleCount,
          (unsigned long)avatarDirectSourceCount,
          (unsigned long)avatarPrimarySourceCount,
          (unsigned long)avatarSecondarySourceCount,
          (unsigned long)avatarIconSourceCount,
          (unsigned long)avatarConversationIconCount,
          (unsigned long)avatarCustomizedBlockCount,
          (unsigned long)avatarCustomizedOnlyCount,
          (unsigned long)avatarNoCandidateCount);
    MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-avatar-no-candidate-shape noCandidate=%lu modelTypeHistogram=%@ serviceTypeHistogram=%@ conversationTypeHistogram=%@ numericOnly=1 identityLogged=0 nicknameLogged=0 URLLogged=0 avatarBytesLogged=0",
          (unsigned long)avatarNoCandidateCount,
          MFObservedNumericHistogramDescription(noCandidateModelTypes),
          MFObservedNumericHistogramDescription(noCandidateServiceTypes),
          MFObservedNumericHistogramDescription(
              noCandidateConversationTypes));
    if (!complete) {
        return;
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *structure =
        [NSMutableArray arrayWithCapacity:candidates.count];
    for (NSDictionary<NSString *, id> *candidate in candidates) {
        NSDictionary<NSString *, id> *values = candidate[@"values"];
        NSIndexPath *indexPath = candidate[@"indexPath"];
        [structure addObject:@{
            @"identity": candidate[@"identity"],
            @"nickname": values[@"nickname"] ?: @"",
            @"nativeOrder": @((NSUInteger)indexPath.row),
            @"conversationType": values[@"conversationType"] ?: @0
        }];
    }
    BOOL structureChanged = ![structure isEqualToArray:
        self.runtime.lastDouyinInventoryStructure];
    BOOL avatarChanged = NO;
    NSUInteger addedSessionCount = 0;
    for (NSDictionary<NSString *, id> *candidate in candidates) {
        NSString *identity = candidate[@"identity"];
        NSDictionary<NSString *, id> *values =
            [candidate[@"values"] isKindOfClass:NSDictionary.class] ?
                candidate[@"values"] : nil;
        MFPlatformQuickReplySession *session =
            [candidate[@"existingSession"]
                isKindOfClass:MFPlatformQuickReplySession.class] ?
                    candidate[@"existingSession"] : nil;
        NSData *avatarData =
            [candidate[@"avatarData"] isKindOfClass:NSData.class] ?
                candidate[@"avatarData"] : nil;
        NSData *previousAvatar = session.avatarData;
        BOOL previousPlaceholder = session == nil ||
            session.avatarIsPlaceholder;
        BOOL sessionWasMissing = session == nil;
        session = [self.runtime upsertIdentity:identity
                              nickname:values[@"nickname"] ?: @""
                            avatarData:avatarData
                            realAvatar:avatarData.length > 0];
        if (session == nil) {
            return;
        }
        addedSessionCount += sessionWasMissing;
        avatarChanged = avatarChanged ||
            previousPlaceholder != session.avatarIsPlaceholder ||
            !((previousAvatar == nil && session.avatarData == nil) ||
              [previousAvatar isEqualToData:session.avatarData]);
        NSIndexPath *indexPath = candidate[@"indexPath"];
        session.nativeAnchor = candidate[@"model"];
        session.listController = controller;
        session.listIndexPath = indexPath;
        session.nativeListIdentity = values[@"sessionID"] ?:
            session.nativeListIdentity;
        session.nativeOrder = (NSUInteger)indexPath.row;
        session.nativeOrderKnown = YES;
        int64_t unreadCount = 0;
        BOOL unreadKnown = MFObservedInvokeSignedIntegerGetter(
            candidate[@"model"],
            NSClassFromString(MFObservedDouyinChatModelClass),
            @"unreadCount", "q16@0:8", @"AwemeCore",
            MFObservedDouyinUnreadCountOffset, &unreadCount);
        if (unreadKnown && (!session.unreadStateKnown ||
                            session.opaqueHandle.length == 0)) {
            session.unreadPublicationDirty |=
                !session.unreadStateKnown || session.hasUnread != (unreadCount > 0);
            session.unreadStateKnown = YES;
            session.hasUnread = unreadCount > 0;
        }
        NSArray<NSString *> *sessionAvatarURLs =
            [candidate[@"avatarURLs"] isKindOfClass:NSArray.class] ?
                candidate[@"avatarURLs"] : @[];
        session.douyinExactCellAvatarRequired =
            sessionAvatarURLs.count == 0;
        if (values[@"conversationType"] != nil) {
            session.conversationType = [values[@"conversationType"]
                unsignedLongLongValue];
        }
        uint64_t transferType = 0;
        int64_t modelType = 0;
        int64_t serviceType = 0;
        BOOL transferTypeKnown = MFObservedDouyinTransferTypeFromModel(
            candidate[@"model"], session.conversationType,
            &transferType, &modelType, &serviceType);
        if (transferTypeKnown) {
            session.douyinRouteEligibilityVerified = YES;
            session.douyinTransferTypeKnown = YES;
            session.douyinTransferType = transferType;
            session.douyinModelType = modelType;
            session.douyinServiceType = serviceType;
        }
        [self.runtime scheduleAvatarLoadForSession:session
                                URLStrings:sessionAvatarURLs];
    }
    self.runtime.lastDouyinInventoryStructure = [structure copy];
    BOOL publishRequested = structureChanged || avatarChanged ||
        addedSessionCount > 0;
    MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-inventory-commit pageBindings=%lu globalRecords=%lu addedSessions=%lu structuralDigestChanged=%d stableAvatarChanged=%d publishRequested=%d globalInventoryPreserved=1 dynamicCellRecapture=0 identityLogged=0 avatarBytesLogged=0",
          (unsigned long)structure.count,
          (unsigned long)self.runtime.sessionsByIdentity.count,
          (unsigned long)addedSessionCount,
          structureChanged,
          avatarChanged,
          publishRequested);
    if (publishRequested) {
        [self.runtime publishSessions];
    }
}

- (NSDictionary<NSString *, id> *)douyinIdentityValuesFromModel:(id)model {
    Class modelClass = NSClassFromString(MFObservedDouyinChatModelClass);
    if (model == nil || modelClass == Nil ||
        ![model isKindOfClass:modelClass]) {
        return nil;
    }
    id conversation = MFObservedInvokeObjectGetter(
        model, modelClass, @"conversation", @"AwemeCore",
        MFObservedDouyinConversationOffset);
    NSString *sessionID = MFObservedDouyinSessionIDFromModel(model);
    NSDictionary<NSString *, id> *conversationValues = [self
        douyinIdentityValuesFromConversation:conversation
                            expectedSessionID:sessionID];
    if (conversationValues == nil) {
        return nil;
    }
    NSMutableDictionary<NSString *, id> *values =
        [conversationValues mutableCopy];
    BOOL conversationIcon = [conversationValues[@"avatarURLs"]
        isKindOfClass:NSArray.class] &&
        [conversationValues[@"avatarURLs"] count] > 0;
    MFObservedDouyinAvatarSources avatarSources = {0};
    NSArray<NSString *> *avatarURLs =
        MFObservedDouyinAvatarURLsFromModel(model, &avatarSources);
    if (avatarURLs.count > 0) {
        values[@"avatarURLs"] = avatarURLs;
    }
    values[@"avatarSourceDirect"] = @(avatarSources.direct);
    values[@"avatarSourcePrimary"] = @(avatarSources.primary);
    values[@"avatarSourceSecondary"] = @(avatarSources.secondary);
    values[@"avatarSourceIcon"] = @(avatarSources.icon);
    values[@"avatarSourceCustomizedBlock"] = @(
        avatarSources.customizedBlock);
    values[@"avatarSourceConversationIcon"] = @(conversationIcon);
    return [values copy];
}

- (NSDictionary<NSString *, id> *)douyinIdentityValuesFromConversation:
        (id)conversation
                        expectedSessionID:(NSString *)sessionID {
    Class conversationClass = NSClassFromString(
        MFObservedDouyinConversationClass);
    NSUInteger conversationDepth = NSNotFound;
    if (!MFObservedClassMatchesExpectedBase(
            conversation, conversationClass, 3, &conversationDepth)) {
        return nil;
    }
    NSString *conversationID = MFQuickReplyStringFromValue(
        MFObservedInvokeObjectGetter(
            conversation, conversationClass, @"identifier", @"AwemeCore",
            MFObservedDouyinConversationIdentifierOffset));
    NSString *shortID = MFQuickReplyStringFromValue(
        MFObservedInvokeObjectGetter(
            conversation, conversationClass, @"shortID", @"AwemeCore",
            MFObservedDouyinConversationShortIDOffset));
    uint64_t conversationType = 0;
    BOOL conversationTypeKnown = MFObservedInvokeUnsignedIntegerGetter(
        conversation, conversationClass, @"type", @"AwemeCore",
        MFObservedDouyinConversationTypeOffset, &conversationType);
    int64_t sortOrder = 0;
    BOOL sortOrderKnown = MFObservedInvokeSignedIntegerGetter(
        conversation, conversationClass, @"sortOrder", "q16@0:8",
        @"AwemeCore", MFObservedDouyinConversationSortOrderOffset,
        &sortOrder);
    BOOL exactSessionIdentifier = sessionID.length == 0 ||
        [sessionID isEqualToString:conversationID];
    if (!exactSessionIdentifier ||
        !MFQuickReplyIdentityComponentIsValid(conversationID, 12) ||
        shortID.length != 19 ||
        !MFQuickReplyIdentityComponentIsValid(shortID, 19) ||
        !conversationTypeKnown || conversationType == 0 ||
        !sortOrderKnown ||
        conversationType > UINT32_MAX) {
        return nil;
    }
    NSString *nickname = MFQuickReplyStringFromValue(
        MFObservedInvokeObjectGetter(
            conversation, conversationClass, @"name", @"AwemeCore",
            MFObservedDouyinConversationNameOffset));
    id icon = MFObservedInvokeObjectGetter(
        conversation, conversationClass, @"icon", @"AwemeCore",
        MFObservedDouyinConversationIconOffset);
    NSArray<NSString *> *avatarURLs =
        MFObservedDouyinAvatarURLsFromValue(icon);
    NSMutableDictionary<NSString *, id> *values = [@{
        @"conversationID": conversationID,
        @"shortID": shortID,
        @"sessionID": sessionID.length > 0 ? sessionID : conversationID,
        @"exactSessionIdentifier": @"1",
        @"conversationType": @(conversationType),
        @"sortOrder": @(sortOrder),
        @"nickname": nickname.length <= 256 ? nickname : @"",
        @"conversationDepth": [NSString stringWithFormat:@"%lu",
            (unsigned long)conversationDepth]
    } mutableCopy];
    if (avatarURLs.count > 0) {
        values[@"avatarURLs"] = avatarURLs;
    }
    return [values copy];
}

- (id)douyinRouteModelForSession:(MFPlatformQuickReplySession *)session
                         converted:(BOOL *)convertedOut {
    if (convertedOut != NULL) {
        *convertedOut = NO;
    }
    if (session == nil) {
        return nil;
    }
    Class modelClass = NSClassFromString(MFObservedDouyinChatModelClass);
    Class conversationClass = NSClassFromString(
        MFObservedDouyinConversationClass);
    id routeModel = [session.nativeAnchor isKindOfClass:modelClass] ?
        session.nativeAnchor : nil;
    BOOL conversionInvoked = NO;
    BOOL conversionContract = NO;
    if (routeModel == nil && MFObservedClassMatchesExpectedBase(
            session.nativeAnchor, conversationClass, 3, NULL)) {
        Class utilityClass = NSClassFromString(
            MFObservedDouyinConversationUtilClass);
        Class utilityMetaClass = object_getClass(utilityClass);
        SEL selector = NSSelectorFromString(@"awe_convertToChatModel:");
        IMP implementation = NULL;
        conversionContract = MFObservedMethodContract(
            utilityMetaClass, selector, "@24@0:8@16", @"AwemeCore",
            MFObservedDouyinConvertChatModelOffset, &implementation);
        if (conversionContract) {
            conversionInvoked = YES;
            @try {
                routeModel = ((id (*)(id, SEL, id))(void *)implementation)(
                    utilityClass, selector, session.nativeAnchor);
            } @catch (__unused NSException *exception) {
                routeModel = nil;
            }
        }
    }
    NSDictionary<NSString *, id> *values =
        [routeModel isKindOfClass:modelClass] ?
            [self douyinIdentityValuesFromModel:routeModel] : nil;
    NSString *candidateIdentity = values == nil ? nil :
        [NSString stringWithFormat:@"douyin|%@|%@",
            values[@"conversationID"], values[@"shortID"]];
    BOOL identityMatched = [candidateIdentity
        isEqualToString:session.identity];
    BOOL fromIMSDK = NO;
    BOOL fromIMSDKKnown = MFObservedInvokeBoolGetter(
        routeModel, modelClass, @"isFromIMSDK", @"AwemeCore",
        MFObservedDouyinIsFromIMSDKOffset, &fromIMSDK);
    NSNumber *conversationType = [values[@"conversationType"]
        isKindOfClass:NSNumber.class] ? values[@"conversationType"] : nil;
    BOOL typeMatched = conversationType != nil &&
        (session.conversationType == 0 ||
         session.conversationType == conversationType.unsignedLongLongValue);
    BOOL ready = routeModel != nil && identityMatched &&
        fromIMSDKKnown && fromIMSDK && typeMatched;
    MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-route-model-converted ready=%d existingModel=%d conversionContract=%d conversionInvoked=%d modelReturned=%d identityMatched=%d fromIMKnown=%d fromIM=%d typeMatched=%d identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
          ready,
          [session.nativeAnchor isKindOfClass:modelClass],
          conversionContract,
          conversionInvoked,
          routeModel != nil,
          identityMatched,
          fromIMSDKKnown,
          fromIMSDK,
          typeMatched);
    if (!ready) {
        return nil;
    }
    session.nativeAnchor = routeModel;
    session.nativeListIdentity = values[@"sessionID"] ?:
        session.nativeListIdentity;
    if (session.conversationType == 0) {
        session.conversationType = conversationType.unsignedLongLongValue;
    }
    if (convertedOut != NULL) {
        *convertedOut = conversionInvoked;
    }
    return routeModel;
}

- (BOOL)commitDouyinInventoryFromBaseController:(id)baseController
                           expectedConversationCount:
                               (NSUInteger)expectedConversationCount
                           requireCompleteInventory:
                               (BOOL)requireCompleteInventory {
    return [self commitDouyinInventoryFromBaseController:baseController
                               expectedConversationCount:expectedConversationCount
                               requireCompleteInventory:requireCompleteInventory
                                        tolerateInvalid:NO
                                           pruneMissing:requireCompleteInventory];
}

// What Douyin has loaded so far, merged into the Dock (426): conversations
// that cannot be read are skipped one by one instead of failing the whole
// list, and none is removed unless `pruneMissing` (Douyin reports its list
// fully loaded). The strict commit above still decides the full inventory.
- (BOOL)mergeDouyinInventoryFromBaseController:(id)baseController
                                  pruneMissing:(BOOL)pruneMissing
                                       trigger:(NSString *)trigger {
    Class baseClass = NSClassFromString(MFObservedDouyinBaseDataControllerClass);
    id baseArray = MFObservedInvokeObjectGetter(
        baseController, baseClass, @"chatArray", @"AwemeCore",
        MFObservedDouyinBaseChatArrayOffset);
    NSUInteger count = [baseArray isKindOfClass:NSArray.class] ? [(NSArray *)baseArray count] : 0;
    NSUInteger before = self.runtime.sessionsByIdentity.count;
    BOOL merged = count > 0 && [self commitDouyinInventoryFromBaseController:baseController
                                                   expectedConversationCount:count
                                                   requireCompleteInventory:NO
                                                            tolerateInvalid:YES
                                                               pruneMissing:pruneMissing];
    MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-inventory-merge trigger=%@ loaded=%lu merged=%d pruneMissing=%d sessionsBefore=%lu sessionsAfter=%lu identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
          trigger ?: @"unknown", (unsigned long)count, merged, pruneMissing,
          (unsigned long)before, (unsigned long)self.runtime.sessionsByIdentity.count);
    return merged;
}

- (BOOL)commitDouyinInventoryFromBaseController:(id)baseController
                           expectedConversationCount:
                               (NSUInteger)expectedConversationCount
                           requireCompleteInventory:
                               (BOOL)requireCompleteInventory
                                    tolerateInvalid:(BOOL)tolerateInvalid
                                       pruneMissing:(BOOL)pruneMissing {
    if (!NSThread.isMainThread || baseController == nil ||
        expectedConversationCount == 0 ||
        expectedConversationCount > MFObservedMaximumSessions) {
        return NO;
    }
    Class baseClass = NSClassFromString(
        MFObservedDouyinBaseDataControllerClass);
    Class modelClass = NSClassFromString(
        MFObservedDouyinChatModelClass);
    id candidateArray = MFObservedInvokeObjectGetter(
        baseController, baseClass, @"chatArray", @"AwemeCore",
        MFObservedDouyinBaseChatArrayOffset);
    NSArray *baseArray = [candidateArray isKindOfClass:NSArray.class] ?
        candidateArray : nil;
    Class transferClass = NSClassFromString(
        MFObservedDouyinHighLevelTransferClass);
    IMP transferImplementation = NULL;
    BOOL transferContract = transferClass != Nil &&
        MFObservedMethodContract(
            object_getClass(transferClass),
            NSSelectorFromString(
                @"transferToMessageVCWithConversationID:conversationType:fromVC:extension:completion:"),
            "v56@0:8@16Q24@32@40@?48", @"AwemeCore",
            MFObservedDouyinHighLevelTransferOffset,
            &transferImplementation);
    if (baseArray.count == 0 ||
        baseArray.count > MFObservedMaximumSessions) {
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-inventory-commit phase=%@ ready=0 reason=base-array-unavailable reported=%lu expected=%lu accepted=0 currentProcessModels=1 storePublishRequested=0 pageIndependent=1 atomic=1 identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
              requireCompleteInventory ? @"final-full" : @"current-prefix",
              (unsigned long)baseArray.count,
              (unsigned long)expectedConversationCount);
        return NO;
    }
    NSUInteger eligibleCount = 0;
    NSUInteger excludedCount = 0;
    NSUInteger eligibilityUnknownCount = 0;
    NSUInteger unresolvedCount = 0;
    NSUInteger duplicateCount = 0;
    NSUInteger invalidConversationTypeCount = 0;
    NSUInteger invalidTransferBindingCount = 0;
    NSUInteger oneToOneTransferCount = 0;
    NSUInteger groupTransferCount = 0;
    NSUInteger modelAvatarCount = 0;
    NSUInteger avatarCandidateCount = 0;
    NSUInteger avatarNoCandidateCount = 0;
    NSMutableSet<NSString *> *currentIdentities = [NSMutableSet set];
    NSMutableArray<NSDictionary<NSString *, id> *> *candidates =
        [NSMutableArray arrayWithCapacity:expectedConversationCount];
    for (NSUInteger index = 0; index < baseArray.count; index += 1) {
        id model = baseArray[index];
        if (![model isKindOfClass:modelClass]) {
            eligibilityUnknownCount += 1;
            continue;
        }
        BOOL fromIMSDK = NO;
        BOOL eligibilityKnown = MFObservedInvokeBoolGetter(
            model, modelClass, @"isFromIMSDK", @"AwemeCore",
            MFObservedDouyinIsFromIMSDKOffset, &fromIMSDK);
        if (!eligibilityKnown) {
            eligibilityUnknownCount += 1;
            continue;
        }
        if (!fromIMSDK) {
            excludedCount += 1;
            continue;
        }
        eligibleCount += 1;
        NSDictionary<NSString *, id> *values =
            [self douyinIdentityValuesFromModel:model];
        NSString *identity = values == nil ? nil :
            [NSString stringWithFormat:@"douyin|%@|%@",
                values[@"conversationID"], values[@"shortID"]];
        if (identity.length == 0) {
            unresolvedCount += 1;
            continue;
        }
        if ([currentIdentities containsObject:identity]) {
            duplicateCount += 1;
            continue;
        }
        NSNumber *conversationType =
            [values[@"conversationType"] isKindOfClass:NSNumber.class] ?
                values[@"conversationType"] : nil;
        if (conversationType == nil ||
            conversationType.unsignedLongLongValue == 0 ||
            conversationType.unsignedLongLongValue > UINT32_MAX) {
            invalidConversationTypeCount += 1;
            continue;
        }
        uint64_t transferType = 0;
        int64_t modelType = 0;
        int64_t serviceType = 0;
        BOOL transferTypeKnown = MFObservedDouyinTransferTypeFromModel(
            model, conversationType.unsignedLongLongValue,
            &transferType, &modelType, &serviceType);
        if (!transferTypeKnown) {
            invalidTransferBindingCount += 1;
            continue;
        }
        oneToOneTransferCount += transferType == 0;
        groupTransferCount += transferType == 1;
        [currentIdentities addObject:identity];
        NSArray<NSString *> *avatarURLs =
            [values[@"avatarURLs"] isKindOfClass:NSArray.class] ?
                values[@"avatarURLs"] : @[];
        avatarCandidateCount += avatarURLs.count > 0;
        avatarNoCandidateCount += avatarURLs.count == 0;
        UIImage *modelAvatarImage =
            MFObservedDouyinAvatarImageFromModel(model);
        NSData *avatarData = MFQuickReplyNormalizedAvatarData(
            modelAvatarImage);
        modelAvatarCount += avatarData.length > 0;
        [candidates addObject:@{
            @"identity": identity,
            @"values": values,
            @"model": model,
            @"nativeOrder": @(index),
            @"transferType": @(transferType),
            @"modelType": @(modelType),
            @"serviceType": @(serviceType),
            @"avatarData": avatarData ?: NSNull.null,
            @"avatarURLs": avatarURLs
        }];
    }
    BOOL projectionValid = transferContract && candidates.count > 0 &&
        candidates.count == eligibleCount &&
        currentIdentities.count == candidates.count &&
        eligibilityUnknownCount == 0 && unresolvedCount == 0 &&
        duplicateCount == 0 && invalidConversationTypeCount == 0 &&
        invalidTransferBindingCount == 0;
    BOOL complete = tolerateInvalid ? (transferContract && candidates.count > 0) :
        projectionValid && (!requireCompleteInventory ||
        (eligibleCount == expectedConversationCount &&
         candidates.count == expectedConversationCount &&
         currentIdentities.count == expectedConversationCount));
    if (requireCompleteInventory) {
        MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-full-inventory-commit ready=%d reported=%lu expected=%lu eligible=%lu excluded=%lu eligibilityUnknown=%lu accepted=%lu unresolved=%lu duplicates=%lu invalidConversationType=%lu invalidTransferBinding=%lu oneToOneTransfer=%lu groupTransfer=%lu transferMapping=tim-1-2_to_native-0-1 transferContract=%d modelAvatarCount=%lu avatarCandidateCount=%lu avatarNoCandidate=%lu nativeOrderSource=base-array stableIdentity=sessionId-conversation pageIndependent=1 atomic=1 storePublishRequested=%d phase=final-full currentProcessModels=1 identityLogged=0 nicknameLogged=0 URLLogged=0 avatarBytesLogged=0",
              complete,
              (unsigned long)baseArray.count,
              (unsigned long)expectedConversationCount,
              (unsigned long)eligibleCount,
              (unsigned long)excludedCount,
              (unsigned long)eligibilityUnknownCount,
              (unsigned long)candidates.count,
              (unsigned long)unresolvedCount,
              (unsigned long)duplicateCount,
              (unsigned long)invalidConversationTypeCount,
              (unsigned long)invalidTransferBindingCount,
              (unsigned long)oneToOneTransferCount,
              (unsigned long)groupTransferCount,
              transferContract,
              (unsigned long)modelAvatarCount,
              (unsigned long)avatarCandidateCount,
              (unsigned long)avatarNoCandidateCount,
              complete);
    } else {
        MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-current-prefix-commit phase=current-prefix ready=%d reported=%lu reference=%lu eligible=%lu excluded=%lu accepted=%lu unresolved=%lu duplicates=%lu invalidConversationType=%lu invalidTransferBinding=%lu transferContract=%d modelAvatarCount=%lu avatarCandidateCount=%lu avatarNoCandidate=%lu nativeOrderSource=base-array currentProcessModels=1 prefixPrunedMissingSessions=0 storePublishRequested=%d identityLogged=0 nicknameLogged=0 URLLogged=0 avatarBytesLogged=0",
              complete,
              (unsigned long)baseArray.count,
              (unsigned long)expectedConversationCount,
              (unsigned long)eligibleCount,
              (unsigned long)excludedCount,
              (unsigned long)candidates.count,
              (unsigned long)unresolvedCount,
              (unsigned long)duplicateCount,
              (unsigned long)invalidConversationTypeCount,
              (unsigned long)invalidTransferBindingCount,
              transferContract,
              (unsigned long)modelAvatarCount,
              (unsigned long)avatarCandidateCount,
              (unsigned long)avatarNoCandidateCount,
              complete);
    }
    if (!complete) {
        return NO;
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *structure =
        [NSMutableArray arrayWithCapacity:candidates.count];
    for (NSDictionary<NSString *, id> *candidate in candidates) {
        NSDictionary<NSString *, id> *values = candidate[@"values"];
        [structure addObject:@{
            @"identity": candidate[@"identity"],
            @"nickname": values[@"nickname"] ?: @"",
            @"nativeOrder": candidate[@"nativeOrder"],
            @"conversationType": values[@"conversationType"]
        }];
    }
    for (NSDictionary<NSString *, id> *candidate in candidates) {
        NSString *identity = candidate[@"identity"];
        NSDictionary<NSString *, id> *values = candidate[@"values"];
        NSData *avatarData =
            [candidate[@"avatarData"] isKindOfClass:NSData.class] ?
                candidate[@"avatarData"] : nil;
        MFPlatformQuickReplySession *session = [self.runtime upsertIdentity:identity
            nickname:values[@"nickname"] ?: @""
            avatarData:avatarData
            realAvatar:avatarData.length > 0];
        if (session == nil) {
            return NO;
        }
        session.nativeAnchor = candidate[@"model"];
        session.nativeListIdentity = values[@"sessionID"];
        session.nativeOrder = [candidate[@"nativeOrder"]
            unsignedIntegerValue];
        session.nativeOrderKnown = YES;
        session.conversationType = [values[@"conversationType"]
            unsignedLongLongValue];
        session.douyinRouteEligibilityVerified = YES;
        session.douyinTransferTypeKnown = YES;
        session.douyinTransferType = [candidate[@"transferType"]
            unsignedLongLongValue];
        session.douyinModelType = [candidate[@"modelType"]
            longLongValue];
        session.douyinServiceType = [candidate[@"serviceType"]
            longLongValue];
        int64_t unreadCount = 0;
        BOOL unreadKnown = MFObservedInvokeSignedIntegerGetter(
            candidate[@"model"],
            NSClassFromString(MFObservedDouyinChatModelClass),
            @"unreadCount", "q16@0:8", @"AwemeCore",
            MFObservedDouyinUnreadCountOffset, &unreadCount);
        if (unreadKnown && (!session.unreadStateKnown ||
                            session.opaqueHandle.length == 0)) {
            session.unreadPublicationDirty |=
                !session.unreadStateKnown || session.hasUnread != (unreadCount > 0);
            session.unreadStateKnown = YES;
            session.hasUnread = unreadCount > 0;
        }
        NSArray<NSString *> *avatarURLs =
            [candidate[@"avatarURLs"] isKindOfClass:NSArray.class] ?
                candidate[@"avatarURLs"] : @[];
        session.douyinExactCellAvatarRequired = avatarURLs.count == 0;
        [self.runtime scheduleAvatarLoadForSession:session
                                URLStrings:avatarURLs];
    }
    NSUInteger prunedMissingSessions = 0;
    if (pruneMissing) {
        for (NSString *identity in self.runtime.sessionsByIdentity.allKeys.copy) {
            if (![currentIdentities containsObject:identity]) {
                MFPlatformQuickReplySession *retired = self.runtime.sessionsByIdentity[identity];
                NSString *retiredHandle = retired.opaqueHandle;
                if (retiredHandle.length > 0 && self.runtime.sessionsByHandle[retiredHandle] == retired)
                    [self.runtime.sessionsByHandle removeObjectForKey:retiredHandle];
                [self.runtime.sessionsByIdentity removeObjectForKey:identity];
                prunedMissingSessions += 1;
            }
        }
        MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-inventory-cleanup phase=final-full finalPrunedMissingSessions=%lu currentProcessModels=1 identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
              (unsigned long)prunedMissingSessions);
    }
    self.runtime.lastDouyinInventoryStructure = [structure copy];
    self.runtime.douyinLiveInventoryKnown = YES;
    [self.runtime publishSessions];
    return YES;
}

- (BOOL)publishDouyinCurrentPrefixIfPossibleFromBaseController:
            (id)baseController
                           expectedConversationCount:
                               (NSUInteger)expectedConversationCount
                                      prefixTrigger:(NSString *)prefixTrigger {
    if (!NSThread.isMainThread || self.runtime.douyinCurrentPrefixPublished ||
        baseController == nil || expectedConversationCount == 0 ||
        expectedConversationCount > MFObservedMaximumSessions) {
        return self.runtime.douyinCurrentPrefixPublished;
    }
    BOOL published = [self
        commitDouyinInventoryFromBaseController:baseController
        expectedConversationCount:expectedConversationCount
        requireCompleteInventory:NO];
    if (published) {
        self.runtime.douyinCurrentPrefixPublished = YES;
    }
    MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-current-prefix-publication prefixTrigger=%@ published=%d currentProcessModels=1 finalInventoryComplete=0 staleStoreBootstrap=0 identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
          prefixTrigger ?: @"unknown", published);
    return published;
}

- (BOOL)canCommitDouyinFullInventoryRefreshRevision:(uint64_t)revision {
    return MFDouyinInventoryRefreshCanCommit(
        self.runtime.douyinInventoryRefreshState, revision);
}

- (BOOL)finishDouyinFullInventoryRefreshRevision:(uint64_t)revision
                                         committed:(BOOL)committed {
    MFDouyinInventoryRefreshState refreshState =
        self.runtime.douyinInventoryRefreshState;
    BOOL recorded = MFDouyinInventoryRefreshFinish(
        &refreshState, revision, committed);
    self.runtime.douyinInventoryRefreshState = refreshState;
    return committed && recorded;
}

- (BOOL)startDouyinFullInventoryLoadIfPossible {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf refreshDouyinGlobalInventory];
        });
        return NO;
    }
    if (self.runtime.douyinFullInventoryLoadStarted ||
        ![self.runtime.platformIdentifier isEqualToString:@"douyin"]) {
        return self.runtime.douyinFullInventoryLoadStarted;
    }
    MFDouyinInventoryRefreshState refreshState =
        self.runtime.douyinInventoryRefreshState;
    if (!MFDouyinInventoryRefreshHasPendingWork(refreshState)) {
        return YES;
    }
    Class baseClass = NSClassFromString(
        MFObservedDouyinBaseDataControllerClass);
    Class baseMetaClass = object_getClass(baseClass);
    IMP sharedImplementation = NULL;
    BOOL sharedContract = MFObservedMethodContract(
        baseMetaClass, NSSelectorFromString(@"sharedInstance"),
        "@16@0:8", @"AwemeCore",
        MFObservedDouyinBaseDataControllerSharedOffset,
        &sharedImplementation);
    BOOL sharedInvoked = NO;
    BOOL sharedThrew = NO;
    id baseController = nil;
    if (sharedContract && sharedImplementation != NULL) {
        sharedInvoked = YES;
        @try {
            baseController = ((id (*)(id, SEL))(void *)
                sharedImplementation)(
                    baseClass, NSSelectorFromString(@"sharedInstance"));
        } @catch (__unused NSException *exception) {
            sharedThrew = YES;
        }
    }
    IMP baseLoadImplementation = NULL;
    BOOL baseLoadContract = MFObservedMethodContract(
        baseClass,
        NSSelectorFromString(@"loadRemainingChatListWithCompletion:"),
        "v24@0:8@?16", @"AwemeCore",
        MFObservedDouyinBaseLoadRemainingOffset,
        &baseLoadImplementation);
    IMP unusedImplementation = NULL;
    BOOL createChildrenContract = MFObservedMethodContract(
        baseClass,
        NSSelectorFromString(@"createChildDataControllersIfNeeded"),
        "v16@0:8", @"AwemeCore",
        MFObservedDouyinBaseCreateChildrenOffset,
        &unusedImplementation);
    BOOL setupContract = MFObservedMethodContract(
        baseClass, NSSelectorFromString(@"setupIMDataWithContext:"),
        "v24@0:8@16", @"AwemeCore",
        MFObservedDouyinBaseSetupIMDataOffset, &unusedImplementation);
    id refactorController = MFObservedInvokeObjectGetter(
        baseController, baseClass, @"chatDataController", @"AwemeCore",
        MFObservedDouyinBaseChatDataControllerOffset);
    Class refactorClass = NSClassFromString(
        MFObservedDouyinRefactorDataControllerClass);
    BOOL refactorExact = refactorController != nil &&
        object_getClass(refactorController) == refactorClass;
    id refactorManager = MFObservedInvokeObjectGetter(
        refactorController, refactorClass, @"chatDataManager", @"AwemeCore",
        MFObservedDouyinRefactorChatDataManagerOffset);
    id refactorConfig = MFObservedInvokeObjectGetter(
        refactorController, refactorClass, @"config", @"AwemeCore",
        MFObservedDouyinRefactorConfigOffset);
    BOOL refactorLoadContract = refactorExact && MFObservedMethodContract(
        refactorClass,
        NSSelectorFromString(@"loadRemainingChatListWithCompletion:"),
        "v24@0:8@?16", @"AwemeCore",
        MFObservedDouyinRefactorLoadOffset, &unusedImplementation);
    NSDictionary<NSString *, NSNumber *> *(^readState)(id, id) =
        ^NSDictionary<NSString *, NSNumber *> *(id base, id refactor) {
        id baseArray = MFObservedInvokeObjectGetter(
            base, baseClass, @"chatArray", @"AwemeCore",
            MFObservedDouyinBaseChatArrayOffset);
        id baseDictionary = MFObservedInvokeObjectGetter(
            base, baseClass, @"chatDict", @"AwemeCore",
            MFObservedDouyinBaseChatDictionaryOffset);
        BOOL baseArrayKnown = [baseArray isKindOfClass:NSArray.class] &&
            [(NSArray *)baseArray count] <= MFObservedMaximumSessions;
        BOOL baseDictionaryKnown =
            [baseDictionary isKindOfClass:NSDictionary.class] &&
            [(NSDictionary *)baseDictionary count] <=
                MFObservedMaximumSessions;
        BOOL baseHasMore = NO;
        BOOL baseHasMoreKnown = MFObservedInvokeBoolGetter(
            base, baseClass, @"hasMoreChat", @"AwemeCore",
            MFObservedDouyinBaseHasMoreChatOffset, &baseHasMore);
        BOOL firstPageFinished = NO;
        BOOL firstPageKnown = MFObservedInvokeBoolGetter(
            base, baseClass, @"isFinishedLoadFirstPageData", @"AwemeCore",
            MFObservedDouyinBaseFinishedFirstPageOffset,
            &firstPageFinished);
        int64_t refactorCount = 0;
        BOOL refactorCountKnown = MFObservedInvokeSignedIntegerGetter(
            refactor, refactorClass, @"chatCount", "q16@0:8",
            @"AwemeCore", MFObservedDouyinRefactorChatCountOffset,
            &refactorCount);
        BOOL refactorHasMore = NO;
        BOOL refactorHasMoreKnown = MFObservedInvokeBoolGetter(
            refactor, refactorClass, @"hasMore", @"AwemeCore",
            MFObservedDouyinRefactorHasMoreOffset, &refactorHasMore);
        BOOL refactorHasMoreRemote = NO;
        BOOL refactorHasMoreRemoteKnown = MFObservedInvokeBoolGetter(
            refactor, refactorClass, @"hasMoreRemoteChat", @"AwemeCore",
            MFObservedDouyinRefactorHasMoreRemoteOffset,
            &refactorHasMoreRemote);
        Class coreFactoryClass = NSClassFromString(
            MFObservedDouyinCoreFactoryClass);
        id coreFactory = MFObservedInvokeClassObjectGetter(
            coreFactoryClass, @"sharedInstance", @"AwemeCore",
            MFObservedDouyinCoreFactorySharedOffset);
        id globalManager = MFObservedInvokeObjectGetter(
            coreFactory, coreFactoryClass, @"chatDataManager", @"AwemeCore",
            MFObservedDouyinGlobalChatManagerOffset);
        id globalDictionary = MFObservedInvokeObjectGetter(
            globalManager,
            NSClassFromString(MFObservedDouyinGlobalChatManagerClass),
            @"chatDict", @"AwemeCore",
            MFObservedDouyinGlobalChatDictionaryOffset);
        BOOL globalCountKnown =
            [globalDictionary isKindOfClass:NSDictionary.class] &&
            [(NSDictionary *)globalDictionary count] <=
                MFObservedMaximumSessions;
        return @{
            @"baseArrayKnown": @(baseArrayKnown),
            @"baseArrayCount": @(baseArrayKnown ?
                [(NSArray *)baseArray count] : 0),
            @"baseDictionaryKnown": @(baseDictionaryKnown),
            @"baseDictionaryCount": @(baseDictionaryKnown ?
                [(NSDictionary *)baseDictionary count] : 0),
            @"baseHasMoreKnown": @(baseHasMoreKnown),
            @"baseHasMore": @(baseHasMore),
            @"firstPageKnown": @(firstPageKnown),
            @"firstPageFinished": @(firstPageFinished),
            @"refactorCountKnown": @(refactorCountKnown),
            @"refactorCount": @(refactorCount),
            @"refactorHasMoreKnown": @(refactorHasMoreKnown),
            @"refactorHasMore": @(refactorHasMore),
            @"refactorHasMoreRemoteKnown": @(refactorHasMoreRemoteKnown),
            @"refactorHasMoreRemote": @(refactorHasMoreRemote),
            @"globalCountKnown": @(globalCountKnown),
            @"globalCount": @(globalCountKnown ?
                [(NSDictionary *)globalDictionary count] : 0)
        };
    };
    NSDictionary<NSString *, NSNumber *> *initialState =
        readState(baseController, refactorController);
    BOOL contractsReady = sharedContract && sharedInvoked && !sharedThrew &&
        [baseController isKindOfClass:baseClass] && baseLoadContract &&
        createChildrenContract && setupContract && refactorExact &&
        refactorManager != nil && refactorConfig != nil &&
        refactorLoadContract && [initialState[@"baseArrayKnown"] boolValue] &&
        [initialState[@"baseDictionaryKnown"] boolValue] &&
        [initialState[@"baseHasMoreKnown"] boolValue] &&
        [initialState[@"firstPageKnown"] boolValue] &&
        [initialState[@"firstPageFinished"] boolValue] &&
        [initialState[@"refactorCountKnown"] boolValue] &&
        [initialState[@"refactorHasMoreKnown"] boolValue] &&
        [initialState[@"refactorHasMoreRemoteKnown"] boolValue] &&
        [initialState[@"globalCountKnown"] boolValue];
    BOOL readyToPage = contractsReady &&
        [initialState[@"baseHasMore"] boolValue] &&
        [initialState[@"refactorHasMore"] boolValue];
    BOOL alreadyComplete = contractsReady &&
        ![initialState[@"baseHasMore"] boolValue] &&
        ![initialState[@"refactorHasMore"] boolValue] &&
        [initialState[@"globalCount"] unsignedLongValue] > 0 &&
        [initialState[@"globalCount"] unsignedLongValue] ==
            (NSUInteger)[initialState[@"refactorCount"] longLongValue];
    BOOL ready = readyToPage || alreadyComplete;
    MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-full-inventory-load stage=preflight ready=%d contractsReady=%d readyToPage=%d alreadyComplete=%d sharedContract=%d sharedInvoked=%d sharedThrew=%d sharedReturned=%d baseLoadContract=%d createChildrenContract=%d setupContract=%d refactorExact=%d refactorManagerPresent=%d refactorConfigPresent=%d refactorLoadContract=%d initialBaseArrayKnown=%d initialBaseArrayCount=%lu initialBaseDictionaryKnown=%d initialBaseDictionaryCount=%lu initialGlobalCountKnown=%d initialGlobalCount=%lu initialRefactorCountKnown=%d initialRefactorCount=%lld initialBaseHasMoreKnown=%d initialBaseHasMore=%d initialFirstPageKnown=%d initialFirstPageFinished=%d initialRefactorHasMoreKnown=%d initialRefactorHasMore=%d initialRefactorHasMoreRemoteKnown=%d initialRefactorHasMoreRemote=%d maximumPages=%lu pageTimeoutMilliseconds=%ld totalTimeoutMilliseconds=%ld oneInFlight=1 boundedPageLoop=1 zeroProgressStopReason=no-progress baseLoadInvoked=0 createChildrenInvoked=0 setupInvoked=0 identityRead=0 storePublishDeferred=1 navigationInvoked=0 periodicTimer=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
          ready, contractsReady, readyToPage, alreadyComplete,
          sharedContract, sharedInvoked, sharedThrew,
          baseController != nil, baseLoadContract, createChildrenContract,
          setupContract, refactorExact, refactorManager != nil,
          refactorConfig != nil, refactorLoadContract,
          [initialState[@"baseArrayKnown"] boolValue],
          (unsigned long)[initialState[@"baseArrayCount"] unsignedLongValue],
          [initialState[@"baseDictionaryKnown"] boolValue],
          (unsigned long)[initialState[@"baseDictionaryCount"]
            unsignedLongValue],
          [initialState[@"globalCountKnown"] boolValue],
          (unsigned long)[initialState[@"globalCount"] unsignedLongValue],
          [initialState[@"refactorCountKnown"] boolValue],
          [initialState[@"refactorCount"] longLongValue],
          [initialState[@"baseHasMoreKnown"] boolValue],
          [initialState[@"baseHasMore"] boolValue],
          [initialState[@"firstPageKnown"] boolValue],
          [initialState[@"firstPageFinished"] boolValue],
          [initialState[@"refactorHasMoreKnown"] boolValue],
          [initialState[@"refactorHasMore"] boolValue],
          [initialState[@"refactorHasMoreRemoteKnown"] boolValue],
          [initialState[@"refactorHasMoreRemote"] boolValue],
          (unsigned long)MFObservedDouyinFullInventoryMaximumPages,
          (long)llround(
            MFObservedDouyinFullInventoryPageTimeout * 1000.0),
          (long)llround(
            MFObservedDouyinFullInventoryTotalTimeout * 1000.0));
    if (!ready) {
        return NO;
    }
    uint64_t refreshRevision = 0;
    if (!MFDouyinInventoryRefreshTryBegin(
            &refreshState, &refreshRevision)) {
        return NO;
    }
    self.runtime.douyinInventoryRefreshState = refreshState;
    self.runtime.douyinFullInventoryLoadStarted = YES;
    uint64_t sequence = ++self.runtime.douyinFullInventoryLoadSequence;
    if (alreadyComplete) {
        BOOL inventoryCommitted =
            [self canCommitDouyinFullInventoryRefreshRevision:
                refreshRevision] && [self
            commitDouyinInventoryFromBaseController:baseController
            expectedConversationCount:
                [initialState[@"globalCount"] unsignedLongValue]
            requireCompleteInventory:YES];
        BOOL terminalSuccess = [self
            finishDouyinFullInventoryRefreshRevision:refreshRevision
            committed:inventoryCommitted];
        refreshState = self.runtime.douyinInventoryRefreshState;
        self.runtime.douyinFullInventoryLoadStarted = NO;
        self.runtime.douyinFullInventoryLoadFinished = terminalSuccess;
        self.runtime.douyinFullInventoryLoadSucceeded = terminalSuccess;
        self.runtime.douyinGlobalBootstrapComplete =
            refreshState.hasCommittedFullInventory;
        if (terminalSuccess) {
            self.runtime.douyinFullInventoryRetryCount = 0;
            self.runtime.douyinFullInventoryRetryScheduled = NO;
        } else {
            [self scheduleDouyinFullInventoryRetryAfterFailure];
        }
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-full-inventory-load stage=terminal ready=1 stopReason=already-complete completionHasMoreKnown=1 completionHasMore=0 pagesInvoked=0 pagesCompleted=0 progressPages=0 finalBaseArrayCount=%lu finalGlobalCount=%lu finalRefactorCount=%lld finalCountsAligned=1 finalExhausted=1 loadSucceeded=1 inventoryCommitted=%d storePublishRequested=%d pageIndependent=1 oneInFlight=1 boundedPageLoop=1 navigationInvoked=0 periodicTimer=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
              (unsigned long)[initialState[@"baseArrayCount"]
                unsignedLongValue],
              (unsigned long)[initialState[@"globalCount"]
                unsignedLongValue],
              [initialState[@"refactorCount"] longLongValue],
              terminalSuccess,
              terminalSuccess);
        return terminalSuccess;
    }
    if (!refreshState.hasCommittedFullInventory &&
        [initialState[@"baseArrayCount"] unsignedLongValue] > 0) {
        [self publishDouyinCurrentPrefixIfPossibleFromBaseController:
                baseController
            expectedConversationCount:
                [initialState[@"globalCount"] unsignedLongValue]
            prefixTrigger:@"preflight"];
    }
    __weak typeof(self) weakSelf = self;
    __weak id weakBaseController = baseController;
    __weak id weakRefactorController = refactorController;
    NSDate *loadStartedAt = [NSDate date];
    __block NSUInteger pagesInvoked = 0;
    __block NSUInteger pagesCompleted = 0;
    __block NSUInteger progressPages = 0;
    __block uint64_t activePageToken = 0;
    __block void (^runPage)(void) = nil;
    __block __weak void (^weakRunPage)(void) = nil;
    __block void (^finish)(NSString *, BOOL, BOOL) = nil;
    finish = ^(NSString *stopReason, BOOL completionHasMoreKnown,
               BOOL completionHasMore) {
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            if (strongSelf == nil ||
                !strongSelf.runtime.douyinFullInventoryLoadStarted ||
                strongSelf.runtime.douyinFullInventoryLoadSequence !=
                    sequence) {
                return;
            }
            NSDictionary<NSString *, NSNumber *> *finalState =
                readState(weakBaseController, weakRefactorController);
            NSTimeInterval elapsed = [[NSDate date]
                timeIntervalSinceDate:loadStartedAt];
            BOOL finalCountsAligned =
                [finalState[@"globalCountKnown"] boolValue] &&
                [finalState[@"refactorCountKnown"] boolValue] &&
                [finalState[@"globalCount"] unsignedLongValue] > 0 &&
                [finalState[@"globalCount"] unsignedLongValue] ==
                    (NSUInteger)[finalState[@"refactorCount"]
                        longLongValue];
            BOOL finalExhausted =
                [finalState[@"baseHasMoreKnown"] boolValue] &&
                ![finalState[@"baseHasMore"] boolValue] &&
                [finalState[@"refactorHasMoreKnown"] boolValue] &&
                ![finalState[@"refactorHasMore"] boolValue];
            BOOL loadSucceeded = finalCountsAligned && finalExhausted;
            BOOL currentRevision = [strongSelf
                canCommitDouyinFullInventoryRefreshRevision:
                    refreshRevision];
            strongSelf.runtime.douyinFullInventoryLoadStarted = NO;
            BOOL inventoryCommitted = loadSucceeded && currentRevision &&
                [strongSelf
                commitDouyinInventoryFromBaseController:
                    weakBaseController
                expectedConversationCount:
                    [finalState[@"globalCount"] unsignedLongValue]
                requireCompleteInventory:YES];
            // Without the strict full inventory, keep everything that did
            // load; a list Douyin reports fully loaded also drops the
            // conversations that are gone (426).
            if (!inventoryCommitted && currentRevision) {
                [strongSelf mergeDouyinInventoryFromBaseController:weakBaseController
                                                      pruneMissing:finalExhausted
                                                           trigger:@"load-finished"];
            }
            BOOL terminalSuccess = loadSucceeded && inventoryCommitted;
            terminalSuccess = [strongSelf
                finishDouyinFullInventoryRefreshRevision:refreshRevision
                committed:terminalSuccess];
            MFDouyinInventoryRefreshState refreshState =
                strongSelf.runtime.douyinInventoryRefreshState;
            strongSelf.runtime.douyinFullInventoryLoadFinished = terminalSuccess;
            strongSelf.runtime.douyinFullInventoryLoadSucceeded = terminalSuccess;
            strongSelf.runtime.douyinGlobalBootstrapComplete =
                refreshState.hasCommittedFullInventory;
            if (terminalSuccess) {
                strongSelf.runtime.douyinFullInventoryRetryCount = 0;
                strongSelf.runtime.douyinFullInventoryRetryScheduled = NO;
            } else if (!currentRevision &&
                       MFDouyinInventoryRefreshHasPendingWork(
                           refreshState)) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    [strongSelf refreshDouyinGlobalInventory];
                });
            } else {
                [strongSelf scheduleDouyinFullInventoryRetryAfterFailure];
            }
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-full-inventory-load stage=terminal ready=1 stopReason=%@ completionHasMoreKnown=%d completionHasMore=%d pagesInvoked=%lu pagesCompleted=%lu progressPages=%lu maximumPages=%lu elapsedMilliseconds=%ld baseReceiverAlive=%d refactorReceiverAlive=%d finalBaseArrayKnown=%d finalBaseArrayCount=%lu baseArrayGrewFromInitial=%d finalBaseDictionaryKnown=%d finalBaseDictionaryCount=%lu baseDictionaryGrewFromInitial=%d finalGlobalCountKnown=%d finalGlobalCount=%lu globalCountGrewFromInitial=%d finalRefactorCountKnown=%d finalRefactorCount=%lld refactorCountGrewFromInitial=%d finalBaseHasMoreKnown=%d finalBaseHasMore=%d finalFirstPageKnown=%d finalFirstPageFinished=%d finalRefactorHasMoreKnown=%d finalRefactorHasMore=%d finalRefactorHasMoreRemoteKnown=%d finalRefactorHasMoreRemote=%d finalCountsAligned=%d finalExhausted=%d loadSucceeded=%d inventoryCommitted=%d storePublishRequested=%d pageIndependent=1 oneInFlight=1 boundedPageLoop=1 createChildrenInvoked=0 setupInvoked=0 navigationInvoked=0 periodicTimer=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
                  stopReason, completionHasMoreKnown, completionHasMore,
                  (unsigned long)pagesInvoked,
                  (unsigned long)pagesCompleted,
                  (unsigned long)progressPages,
                  (unsigned long)
                    MFObservedDouyinFullInventoryMaximumPages,
                  (long)llround(elapsed * 1000.0),
                  weakBaseController != nil,
                  weakRefactorController != nil,
                  [finalState[@"baseArrayKnown"] boolValue],
                  (unsigned long)[finalState[@"baseArrayCount"]
                    unsignedLongValue],
                  [finalState[@"baseArrayCount"] unsignedLongValue] >
                    [initialState[@"baseArrayCount"] unsignedLongValue],
                  [finalState[@"baseDictionaryKnown"] boolValue],
                  (unsigned long)[finalState[@"baseDictionaryCount"]
                    unsignedLongValue],
                  [finalState[@"baseDictionaryCount"] unsignedLongValue] >
                    [initialState[@"baseDictionaryCount"]
                        unsignedLongValue],
                  [finalState[@"globalCountKnown"] boolValue],
                  (unsigned long)[finalState[@"globalCount"]
                    unsignedLongValue],
                  [finalState[@"globalCount"] unsignedLongValue] >
                    [initialState[@"globalCount"] unsignedLongValue],
                  [finalState[@"refactorCountKnown"] boolValue],
                  [finalState[@"refactorCount"] longLongValue],
                  [finalState[@"refactorCount"] longLongValue] >
                    [initialState[@"refactorCount"] longLongValue],
                  [finalState[@"baseHasMoreKnown"] boolValue],
                  [finalState[@"baseHasMore"] boolValue],
                  [finalState[@"firstPageKnown"] boolValue],
                  [finalState[@"firstPageFinished"] boolValue],
                  [finalState[@"refactorHasMoreKnown"] boolValue],
                  [finalState[@"refactorHasMore"] boolValue],
                  [finalState[@"refactorHasMoreRemoteKnown"] boolValue],
                  [finalState[@"refactorHasMoreRemote"] boolValue],
                  finalCountsAligned,
                  finalExhausted,
                  loadSucceeded,
                  inventoryCommitted,
                  inventoryCommitted);
            runPage = nil;
            weakRunPage = nil;
            finish = nil;
        });
    };
    runPage = ^{
        typeof(self) strongSelf = weakSelf;
        id strongBaseController = weakBaseController;
        id strongRefactorController = weakRefactorController;
        if (strongSelf == nil ||
            !strongSelf.runtime.douyinFullInventoryLoadStarted ||
            strongSelf.runtime.douyinFullInventoryLoadSequence != sequence) {
            return;
        }
        if (strongBaseController == nil ||
            strongRefactorController == nil) {
            finish(@"receiver-lost", NO, NO);
            return;
        }
        if (pagesInvoked >=
                MFObservedDouyinFullInventoryMaximumPages) {
            finish(@"maximum-pages", NO, NO);
            return;
        }
        NSDictionary<NSString *, NSNumber *> *beforeState =
            readState(strongBaseController, strongRefactorController);
        if (![beforeState[@"baseHasMoreKnown"] boolValue]) {
            finish(@"base-has-more-unknown", NO, NO);
            return;
        }
        if (![beforeState[@"baseHasMore"] boolValue]) {
            finish(@"base-has-more-false", YES, NO);
            return;
        }
        NSUInteger pageNumber = pagesInvoked + 1;
        pagesInvoked = pageNumber;
        uint64_t pageToken = ++activePageToken;
        NSDate *pageStartedAt = [NSDate date];
        MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-full-inventory-load stage=page-start page=%lu initialBaseArrayCount=%lu initialBaseDictionaryCount=%lu initialGlobalCount=%lu initialRefactorCount=%lld oneInFlight=1 boundedPageLoop=1 identityLogged=0 contentCaptured=0",
              (unsigned long)pageNumber,
              (unsigned long)[beforeState[@"baseArrayCount"]
                unsignedLongValue],
              (unsigned long)[beforeState[@"baseDictionaryCount"]
                unsignedLongValue],
              (unsigned long)[beforeState[@"globalCount"]
                unsignedLongValue],
              [beforeState[@"refactorCount"] longLongValue]);
        void (^completion)(BOOL) = ^(BOOL hasMore) {
            dispatch_async(dispatch_get_main_queue(), ^{
                typeof(self) completionSelf = weakSelf;
                if (completionSelf == nil ||
                    !completionSelf
                        .runtime.douyinFullInventoryLoadStarted ||
                    completionSelf.runtime.douyinFullInventoryLoadSequence !=
                        sequence ||
                    activePageToken != pageToken) {
                    return;
                }
                activePageToken += 1;
                NSDictionary<NSString *, NSNumber *> *afterState =
                    readState(weakBaseController, weakRefactorController);
                BOOL baseArrayGrew =
                    [afterState[@"baseArrayKnown"] boolValue] &&
                    [beforeState[@"baseArrayKnown"] boolValue] &&
                    [afterState[@"baseArrayCount"] unsignedLongValue] >
                        [beforeState[@"baseArrayCount"] unsignedLongValue];
                BOOL baseDictionaryGrew =
                    [afterState[@"baseDictionaryKnown"] boolValue] &&
                    [beforeState[@"baseDictionaryKnown"] boolValue] &&
                    [afterState[@"baseDictionaryCount"] unsignedLongValue] >
                        [beforeState[@"baseDictionaryCount"]
                            unsignedLongValue];
                BOOL globalCountGrew =
                    [afterState[@"globalCountKnown"] boolValue] &&
                    [beforeState[@"globalCountKnown"] boolValue] &&
                    [afterState[@"globalCount"] unsignedLongValue] >
                        [beforeState[@"globalCount"] unsignedLongValue];
                BOOL refactorCountGrew =
                    [afterState[@"refactorCountKnown"] boolValue] &&
                    [beforeState[@"refactorCountKnown"] boolValue] &&
                    [afterState[@"refactorCount"] longLongValue] >
                        [beforeState[@"refactorCount"] longLongValue];
                BOOL progressed = baseArrayGrew || baseDictionaryGrew ||
                    globalCountGrew || refactorCountGrew;
                pagesCompleted += 1;
                progressPages += progressed;
                NSTimeInterval pageElapsed = [[NSDate date]
                    timeIntervalSinceDate:pageStartedAt];
                MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-full-inventory-load stage=page-completed page=%lu completionHasMore=%d progressed=%d baseArrayGrew=%d baseDictionaryGrew=%d globalCountGrew=%d refactorCountGrew=%d finalBaseArrayCount=%lu finalBaseDictionaryCount=%lu finalGlobalCount=%lu finalRefactorCount=%lld finalBaseHasMoreKnown=%d finalBaseHasMore=%d finalRefactorHasMoreKnown=%d finalRefactorHasMore=%d finalRefactorHasMoreRemoteKnown=%d finalRefactorHasMoreRemote=%d elapsedMilliseconds=%ld oneInFlight=1 boundedPageLoop=1 identityLogged=0 contentCaptured=0",
                      (unsigned long)pageNumber, hasMore, progressed,
                      baseArrayGrew, baseDictionaryGrew,
                      globalCountGrew, refactorCountGrew,
                      (unsigned long)[afterState[@"baseArrayCount"]
                        unsignedLongValue],
                      (unsigned long)[afterState[@"baseDictionaryCount"]
                        unsignedLongValue],
                      (unsigned long)[afterState[@"globalCount"]
                        unsignedLongValue],
                      [afterState[@"refactorCount"] longLongValue],
                      [afterState[@"baseHasMoreKnown"] boolValue],
                      [afterState[@"baseHasMore"] boolValue],
                      [afterState[@"refactorHasMoreKnown"] boolValue],
                      [afterState[@"refactorHasMore"] boolValue],
                      [afterState[@"refactorHasMoreRemoteKnown"] boolValue],
                      [afterState[@"refactorHasMoreRemote"] boolValue],
                      (long)llround(pageElapsed * 1000.0));
                // Every loaded page reaches the Dock at once (426), not
                // only the first one; nothing is removed here.
                if ([afterState[@"baseArrayKnown"] boolValue] &&
                    [afterState[@"baseArrayCount"] unsignedLongValue] > 0 &&
                    [completionSelf mergeDouyinInventoryFromBaseController:weakBaseController
                                                              pruneMissing:NO
                                                                   trigger:@"page-completed"]) {
                    completionSelf.runtime.douyinCurrentPrefixPublished = YES;
                }
                if (!hasMore) {
                    finish(@"completion-has-more-false", YES, NO);
                    return;
                }
                if ([afterState[@"baseHasMoreKnown"] boolValue] &&
                    ![afterState[@"baseHasMore"] boolValue]) {
                    finish(@"base-has-more-false", YES, hasMore);
                    return;
                }
                if (!progressed) {
                    finish(@"no-progress", YES, hasMore);
                    return;
                }
                if (pagesInvoked >=
                        MFObservedDouyinFullInventoryMaximumPages) {
                    finish(@"maximum-pages", YES, hasMore);
                    return;
                }
                dispatch_async(dispatch_get_main_queue(), ^{
                    void (^nextPage)(void) = weakRunPage;
                    if (nextPage != nil) {
                        nextPage();
                    }
                });
            });
        };
        @try {
            ((void (*)(id, SEL, id))(void *)baseLoadImplementation)(
                strongBaseController,
                NSSelectorFromString(
                    @"loadRemainingChatListWithCompletion:"),
                completion);
        } @catch (__unused NSException *exception) {
            activePageToken += 1;
            finish(@"exception", NO, NO);
            return;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
            (int64_t)(MFObservedDouyinFullInventoryPageTimeout *
                NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            typeof(self) timeoutSelf = weakSelf;
            if (timeoutSelf == nil ||
                !timeoutSelf.runtime.douyinFullInventoryLoadStarted ||
                timeoutSelf.runtime.douyinFullInventoryLoadSequence !=
                    sequence ||
                activePageToken != pageToken) {
                return;
            }
            activePageToken += 1;
            finish(@"page-timeout", NO, NO);
        });
    };
    weakRunPage = runPage;
    runPage();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFObservedDouyinFullInventoryTotalTimeout *
            NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil ||
            !strongSelf.runtime.douyinFullInventoryLoadStarted ||
            strongSelf.runtime.douyinFullInventoryLoadSequence != sequence) {
            return;
        }
        activePageToken += 1;
        finish(@"total-timeout", NO, NO);
    });
    return YES;
}

- (void)scheduleDouyinFullInventoryRetryAfterFailure {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf scheduleDouyinFullInventoryRetryAfterFailure];
        });
        return;
    }
    if (![self.runtime.platformIdentifier isEqualToString:@"douyin"] ||
        self.runtime.douyinFullInventoryLoadStarted ||
        self.runtime.douyinFullInventoryRetryScheduled ||
        !MFDouyinInventoryRefreshHasPendingWork(
            self.runtime.douyinInventoryRefreshState) ||
        self.runtime.douyinFullInventoryRetryCount >=
            MFObservedDouyinFullInventoryMaximumRetries) {
        return;
    }
    NSUInteger attempt = self.runtime.douyinFullInventoryRetryCount + 1;
    self.runtime.douyinFullInventoryRetryCount = attempt;
    self.runtime.douyinFullInventoryRetryScheduled = YES;
    NSString *generation = [self.runtime.processGeneration copy] ?: @"";
    NSTimeInterval delay = MFObservedDouyinFullInventoryRetryBaseDelay *
        (NSTimeInterval)(1U << MIN((NSUInteger)3, attempt - 1));
    MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-full-inventory-retry-scheduled attempt=%lu maxAttempts=%lu delayMilliseconds=%ld generationBound=1 identityLogged=0 contentCaptured=0",
          (unsigned long)attempt,
          (unsigned long)MFObservedDouyinFullInventoryMaximumRetries,
          (long)llround(delay * 1000.0));
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil ||
            ![strongSelf.runtime.processGeneration isEqualToString:generation]) {
            return;
        }
        strongSelf.runtime.douyinFullInventoryRetryScheduled = NO;
        if (strongSelf.runtime.douyinFullInventoryLoadStarted ||
            !MFDouyinInventoryRefreshHasPendingWork(
                strongSelf.runtime.douyinInventoryRefreshState)) {
            return;
        }
        BOOL accepted = [strongSelf refreshDouyinGlobalInventory];
        MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-full-inventory-retry-fired attempt=%lu accepted=%d generationBound=1 identityLogged=0 contentCaptured=0",
              (unsigned long)attempt, accepted);
        if (!accepted && !strongSelf.runtime.douyinFullInventoryLoadStarted &&
            MFDouyinInventoryRefreshHasPendingWork(
                strongSelf.runtime.douyinInventoryRefreshState)) {
            [strongSelf scheduleDouyinFullInventoryRetryAfterFailure];
        }
    });
}

- (void)scheduleDouyinVisibleSelectionReconcile {
    uint64_t sequence = ++self.runtime.douyinVisibleSelectionSequence;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil ||
            strongSelf.runtime.douyinVisibleSelectionSequence != sequence ||
            ![strongSelf.runtime.platformIdentifier isEqualToString:@"douyin"]) {
            return;
        }
        UIViewController *visible = MFObservedCurrentVisibleController();
        NSMutableArray<UIViewController *> *queue = [NSMutableArray array];
        if (visible != nil) {
            [queue addObject:visible];
        }
        NSHashTable<UIViewController *> *visited = [NSHashTable
            hashTableWithOptions:NSHashTableObjectPointerPersonality];
        NSString *visibleIdentity = nil;
        NSUInteger visibleIdentityCount = 0;
        for (NSUInteger index = 0;
             index < queue.count && index < 64; index += 1) {
            UIViewController *controller = queue[index];
            if ([visited containsObject:controller]) {
                continue;
            }
            [visited addObject:controller];
            UIView *view = controller.viewIfLoaded;
            BOOL surfaceVisible = view.window != nil && !view.hidden &&
                view.alpha > 0.01;
            NSString *identity = surfaceVisible ?
                MFObservedDouyinIdentityFromController(controller) : nil;
            if (identity.length > 0) {
                visibleIdentityCount += 1;
                if (visibleIdentity == nil) {
                    visibleIdentity = identity;
                } else if (![visibleIdentity isEqualToString:identity]) {
                    visibleIdentity = nil;
                }
            }
            if (controller.presentedViewController != nil &&
                queue.count < 64) {
                [queue addObject:controller.presentedViewController];
            }
            if ([controller isKindOfClass:UINavigationController.class]) {
                UIViewController *next =
                    ((UINavigationController *)controller)
                        .visibleViewController;
                if (next != nil && queue.count < 64) {
                    [queue addObject:next];
                }
                continue;
            }
            if ([controller isKindOfClass:UITabBarController.class]) {
                UIViewController *next =
                    ((UITabBarController *)controller)
                        .selectedViewController;
                if (next != nil && queue.count < 64) {
                    [queue addObject:next];
                }
                continue;
            }
            for (UIViewController *child in
                    controller.childViewControllers) {
                UIView *childView = child.viewIfLoaded;
                if (queue.count >= 64 || childView.window == nil ||
                    childView.hidden || childView.alpha <= 0.01) {
                    continue;
                }
                [queue addObject:child];
            }
        }
        BOOL ambiguous = visibleIdentityCount > 1 &&
            visibleIdentity == nil;
        if (ambiguous) {
            MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-visible-selection-reconciled visibleIdentityCount=%lu ambiguous=1 selectedChanged=0 selectedPresent=%d pageIndependent=1 identityLogged=0",
                  (unsigned long)visibleIdentityCount,
                  strongSelf.runtime.selectedIdentity.length > 0);
            return;
        }
        BOOL selectedChanged = !((strongSelf.runtime.selectedIdentity == nil &&
                                  visibleIdentity == nil) ||
            [strongSelf.runtime.selectedIdentity isEqualToString:visibleIdentity]);
        if (selectedChanged) {
            strongSelf.runtime.selectedIdentity = visibleIdentity;
            [strongSelf.runtime publishSessions];
        }
        MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-visible-selection-reconciled visibleIdentityCount=%lu ambiguous=0 selectedChanged=%d selectedPresent=%d pageIndependent=1 identityLogged=0",
              (unsigned long)visibleIdentityCount,
              selectedChanged,
              visibleIdentity.length > 0);
    });
}

- (void)observeDouyinListDidUpdate:(id)controller {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        __weak id weakController = controller;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf observeDouyinListDidUpdate:weakController];
        });
        return;
    }
    if (![self.runtime.platformIdentifier isEqualToString:@"douyin"] ||
        ![controller isKindOfClass:
            NSClassFromString(MFObservedDouyinListController)]) {
        return;
    }
    self.runtime.latestDouyinListController = controller;
    self.runtime.douyinListRefreshEventCount += 1;
    if (self.runtime.douyinListRefreshScheduled) {
        return;
    }
    self.runtime.douyinListRefreshScheduled = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFObservedDouyinListRefreshDebounce * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil) {
            return;
        }
        UIViewController *listController =
            strongSelf.runtime.latestDouyinListController;
        NSUInteger eventCount = strongSelf.runtime.douyinListRefreshEventCount;
        strongSelf.runtime.douyinListRefreshEventCount = 0;
        strongSelf.runtime.douyinListRefreshScheduled = NO;
        BOOL ready = [listController isKindOfClass:
                NSClassFromString(MFObservedDouyinListController)] &&
            listController.viewIfLoaded.window != nil;
        MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-list-refresh-drained sourceEvents=%lu ready=%d debounceMilliseconds=%ld periodicTimer=0 identityLogged=0",
              (unsigned long)eventCount,
              ready,
              (long)llround(MFObservedDouyinListRefreshDebounce * 1000.0));
        if (!ready) {
            return;
        }
        [strongSelf enumerateDouyinListController:listController];
    });
}

- (void)observeDouyinChatsDidUpdate:(id)manager source:(NSString *)source {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        __weak id weakManager = manager;
        NSString *sourceCopy = [source copy] ?: @"unknown";
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf observeDouyinChatsDidUpdate:weakManager
                                            source:sourceCopy];
        });
        return;
    }
    if (![self.runtime.platformIdentifier isEqualToString:@"douyin"] ||
        manager == nil) {
        return;
    }
    self.runtime.latestDouyinGlobalManager = manager;
    self.runtime.douyinGlobalRefreshEventCount += 1;
    MFDouyinInventoryRefreshState refreshState =
        self.runtime.douyinInventoryRefreshState;
    MFDouyinInventoryRefreshRequest(&refreshState);
    self.runtime.douyinInventoryRefreshState = refreshState;
    self.runtime.douyinFullInventoryRetryCount = 0;
    [self.runtime scheduleUnreadDiagnosticForSource:
        [@"douyin-" stringByAppendingString:source ?: @"unknown"]];
    if (self.runtime.douyinGlobalRefreshScheduled) {
        return;
    }
    self.runtime.douyinGlobalRefreshScheduled = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(0.10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        id latestManager = strongSelf.runtime.latestDouyinGlobalManager;
        NSUInteger eventCount = strongSelf.runtime.douyinGlobalRefreshEventCount;
        strongSelf.runtime.douyinGlobalRefreshEventCount = 0;
        strongSelf.runtime.douyinGlobalRefreshScheduled = NO;
        if (strongSelf == nil ||
            ![latestManager isKindOfClass:NSClassFromString(
                MFObservedDouyinGlobalChatManagerClass)]) {
            return;
        }
        if (strongSelf.runtime.douyinFullInventoryLoadStarted) {
            MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-global-readiness-trigger source=native-chat-update ready=0 coalescedEvents=%lu fullLoadInFlight=1 refreshPending=1 identityLogged=0 avatarURLLogged=0",
                  (unsigned long)eventCount);
            return;
        }
        BOOL ready = [strongSelf refreshDouyinGlobalInventory];
        MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-global-readiness-trigger source=native-chat-update ready=%d coalescedEvents=%lu identityLogged=0 avatarURLLogged=0",
              ready, (unsigned long)eventCount);
    });
}

- (void)scheduleDouyinGlobalBootstrapAttempt:(NSUInteger)attempt {
    if (!self.runtime.started ||
        ![self.runtime.platformIdentifier isEqualToString:@"douyin"] ||
        self.runtime.douyinGlobalBootstrapComplete ||
        self.runtime.douyinFullInventoryLoadStarted ||
        (self.runtime.douyinFullInventoryLoadFinished &&
         self.runtime.douyinFullInventoryLoadSucceeded)) {
        return;
    }
    if (attempt == 0) {
        if (self.runtime.douyinGlobalBootstrapScheduled) {
            return;
        }
        self.runtime.douyinGlobalBootstrapScheduled = YES;
    }
    if (attempt >= MFObservedDouyinBootstrapMaximumAttempts) {
        self.runtime.douyinGlobalBootstrapScheduled = NO;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-global-bootstrap attempt=%lu ready=0 exhausted=1 identityLogged=0 nicknameLogged=0 avatarURLLogged=0",
              (unsigned long)attempt);
        return;
    }
    NSTimeInterval delay = attempt == 0 ? 0.0 : 0.2 * attempt;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil ||
            strongSelf.runtime.douyinGlobalBootstrapComplete) {
            return;
        }
        [strongSelf refreshDouyinGlobalInventory];
        if (strongSelf.runtime.douyinGlobalBootstrapComplete) {
            strongSelf.runtime.douyinGlobalBootstrapScheduled = NO;
        } else if (strongSelf.runtime.douyinFullInventoryLoadStarted ||
                   (strongSelf.runtime.douyinFullInventoryLoadFinished &&
                    strongSelf.runtime.douyinFullInventoryLoadSucceeded)) {
            strongSelf.runtime.douyinGlobalBootstrapScheduled = NO;
        } else {
            [strongSelf scheduleDouyinGlobalBootstrapAttempt:attempt + 1];
        }
    });
}

- (BOOL)commitDouyinAuthoritativeEmptyIfPossibleForKnownEmptyDictionary:
        (BOOL)dictionaryKnownEmpty {
    MFDouyinInventoryRefreshState refreshState =
        self.runtime.douyinInventoryRefreshState;
    if (!MFDouyinInventoryRefreshCanCommitAuthoritativeEmpty(
            refreshState, dictionaryKnownEmpty)) {
        return NO;
    }
    if (self.runtime.douyinPseudonymKeyMaterial == nil) {
        [self scheduleDouyinFullInventoryRetryAfterFailure];
        return NO;
    }
    // An empty live inventory: SpringBoard shows no Douyin conversation.
    NSUInteger retiredCount = self.runtime.sessionsByIdentity.count;
    [self.runtime.sessionsByIdentity removeAllObjects];
    [self.runtime.sessionsByHandle removeAllObjects];
    self.runtime.lastDouyinInventoryStructure = @[];
    self.runtime.douyinLiveInventoryKnown = YES;
    [self.runtime publishSessions];
    BOOL committed = MFDouyinInventoryRefreshCommitAuthoritativeEmpty(
        &refreshState);
    self.runtime.douyinInventoryRefreshState = refreshState;
    self.runtime.douyinGlobalBootstrapComplete =
        refreshState.hasCommittedFullInventory;
    self.runtime.douyinFullInventoryLoadFinished = committed;
    self.runtime.douyinFullInventoryLoadSucceeded = committed;
    self.runtime.douyinFullInventoryRetryCount = 0;
    self.runtime.douyinFullInventoryRetryScheduled = NO;
    uint64_t sequence = ++self.runtime.douyinFullInventoryLoadSequence;
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-authoritative-empty retiredSessions=%lu generation=%llu refreshRevision=%llu livePublishRequested=1 identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
          (unsigned long)retiredCount,
          (unsigned long long)sequence,
          (unsigned long long)refreshState.committedRevision);
    return committed;
}

- (BOOL)refreshDouyinGlobalInventory {
    Class factoryClass = NSClassFromString(MFObservedDouyinCoreFactoryClass);
    Class managerClass = NSClassFromString(
        MFObservedDouyinGlobalChatManagerClass);
    id factory = MFObservedInvokeClassObjectGetter(
        factoryClass, @"sharedInstance", @"AwemeCore",
        MFObservedDouyinCoreFactorySharedOffset);
    id manager = MFObservedInvokeObjectGetter(
        factory, factoryClass, @"chatDataManager", @"AwemeCore",
        MFObservedDouyinGlobalChatManagerOffset);
    id candidate = MFObservedInvokeObjectGetter(
        manager, managerClass, @"chatDict", @"AwemeCore",
        MFObservedDouyinGlobalChatDictionaryOffset);
    BOOL factoryPresent = factory != nil;
    NSString *factoryRuntimeClass = factory == nil ? @"" :
        NSStringFromClass(object_getClass(factory));
    BOOL managerPresent = manager != nil;
    NSString *managerRuntimeClass = manager == nil ? @"" :
        NSStringFromClass(object_getClass(manager));
    BOOL chatDictPresent = candidate != nil;
    NSString *chatDictRuntimeClass = candidate == nil ? @"" :
        NSStringFromClass(object_getClass(candidate));
    NSDictionary *chatDictionary = nil;
    @try {
        chatDictionary = [candidate isKindOfClass:NSDictionary.class] ?
            [candidate copy] : nil;
    } @catch (__unused NSException *exception) {
        chatDictionary = nil;
    }
    if (chatDictionary.count == 0 ||
        chatDictionary.count > MFObservedMaximumSessions) {
        MFDouyinInventoryRefreshState refreshState =
            self.runtime.douyinInventoryRefreshState;
        BOOL dictionaryKnownEmpty = chatDictionary != nil &&
            chatDictionary.count == 0;
        if (MFDouyinInventoryRefreshCanCommitAuthoritativeEmpty(
                refreshState, dictionaryKnownEmpty)) {
            return [self
                commitDouyinAuthoritativeEmptyIfPossibleForKnownEmptyDictionary:
                    dictionaryKnownEmpty];
        }
        BOOL loadSessionsReady = NO;
        BOOL loadSessionsInvokedNow = NO;
        IMP loadSessionsImplementation = NULL;
        SEL loadSessionsSelector = NSSelectorFromString(@"loadSessions");
        if (manager != nil && !self.runtime.douyinLoadSessionsInvoked) {
            loadSessionsReady = MFObservedMethodContract(
                managerClass, loadSessionsSelector, "v16@0:8",
                @"AwemeCore", MFObservedDouyinLoadSessionsOffset,
                &loadSessionsImplementation);
            if (loadSessionsReady) {
                self.runtime.douyinLoadSessionsInvoked = YES;
                loadSessionsInvokedNow = YES;
                @try {
                    ((void (*)(id, SEL))(void *)loadSessionsImplementation)(
                        manager, loadSessionsSelector);
                } @catch (__unused NSException *exception) {
                    loadSessionsInvokedNow = NO;
                }
            }
        }
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-global-bootstrap factoryPresent=%d factoryClass=%@ managerPresent=%d managerClass=%@ chatDictPresent=%d chatDictClass=%@ ready=0 rawCount=%lu accepted=0 directConversationCount=0 modelCount=0 routeEligibilityKnown=0 routeEligible=0 routeEligibilityUnknown=0 rejected=0 exactABI=%d loadSessionsReady=%d loadSessionsInvokedNow=%d loadSessionsInvokedProcess=%d shapeOnly=1 existingProductionGetterResultsOnly=1 diagnosticPrivateInvocation=0 diagnosticGetterInvoked=0 objectAddressLogged=0 identityRead=0 identityLogged=0 nameValueRead=0 nameLogged=0 nicknameLogged=0 avatarBytesLogged=0 URLLogged=0 pathLogged=0 fullPathLogged=0 contentCaptured=0 navigationMutated=0",
              factoryPresent,
              factoryRuntimeClass,
              managerPresent,
              managerRuntimeClass,
              chatDictPresent,
              chatDictRuntimeClass,
              (unsigned long)chatDictionary.count,
              factory != nil && manager != nil && chatDictionary != nil,
              loadSessionsReady,
              loadSessionsInvokedNow,
              self.runtime.douyinLoadSessionsInvoked);
        return NO;
    }
    BOOL loadAccepted = [self startDouyinFullInventoryLoadIfPossible];
    MFDouyinInventoryRefreshState refreshState =
        self.runtime.douyinInventoryRefreshState;
    if (!loadAccepted && !self.runtime.douyinFullInventoryLoadStarted &&
        refreshState.hasCommittedFullInventory &&
        MFDouyinInventoryRefreshHasPendingWork(refreshState)) {
        [self scheduleDouyinFullInventoryRetryAfterFailure];
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-global-bootstrap factoryPresent=%d factoryClass=%@ managerPresent=%d managerClass=%@ chatDictPresent=%d chatDictClass=%@ ready=%d rawCount=%lu exactABI=1 loadSessionsInvokedProcess=%d fullLoadAccepted=%d fullLoadStarted=%d fullLoadFinished=%d fullLoadSucceeded=%d publicationAtomic=1 currentPrefixPublished=%d finalPublicationDeferred=%d pageIndependent=1 shapeOnly=1 existingProductionGetterResultsOnly=1 diagnosticPrivateInvocation=0 diagnosticGetterInvoked=0 objectAddressLogged=0 identityRead=0 identityLogged=0 nameValueRead=0 nameLogged=0 nicknameLogged=0 avatarBytesLogged=0 URLLogged=0 pathLogged=0 fullPathLogged=0 contentCaptured=0 navigationMutated=0",
          factoryPresent,
          factoryRuntimeClass,
          managerPresent,
          managerRuntimeClass,
          chatDictPresent,
          chatDictRuntimeClass,
          self.runtime.douyinGlobalBootstrapComplete,
          (unsigned long)chatDictionary.count,
          self.runtime.douyinLoadSessionsInvoked,
          loadAccepted,
          self.runtime.douyinFullInventoryLoadStarted,
          self.runtime.douyinFullInventoryLoadFinished,
          self.runtime.douyinFullInventoryLoadSucceeded,
          self.runtime.douyinCurrentPrefixPublished,
          !self.runtime.douyinFullInventoryLoadFinished);
    return self.runtime.douyinGlobalBootstrapComplete;
}
