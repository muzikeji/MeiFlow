- (void)openBundleIdentifier:(NSString *)bundleIdentifier
                  fromSource:(MFSmallWindowRequestSource)source {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self openBundleIdentifier:bundleIdentifier fromSource:source];
        });
        return;
    }
    if (self.routerMode) {
        [self routeOpenBundleIdentifier:bundleIdentifier fromSource:source];
    } else {
        [self performOpenBundleIdentifier:bundleIdentifier fromSource:source];
    }
}

- (BOOL)openNotificationBundleIdentifierIfAdmissible:
        (NSString *)bundleIdentifier {
    return [self openNotificationBundleIdentifierIfAdmissible:bundleIdentifier
                                       conversationIdentifier:nil];
}

- (BOOL)openNotificationBundleIdentifierIfAdmissible:
        (NSString *)bundleIdentifier
                             conversationIdentifier:
        (NSString *)conversationIdentifier {
    if (![NSThread isMainThread]) {
        return NO;
    }
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    NSString *normalized = [bundleIdentifier
        stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (root == nil || !root.started || normalized.length == 0 ||
        normalized.length > 255 ||
        ![normalized isEqualToString:bundleIdentifier] ||
        !MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES) ||
        MFSmallWindowInstalledApplicationForBundleIdentifier(normalized) == nil) {
        return NO;
    }
    BOOL exactConversationRequest = conversationIdentifier.length > 0 &&
        MFSmallWindowConversationHandleExists(normalized,
                                               conversationIdentifier);
    NSString *admittedConversationIdentifier = exactConversationRequest ?
        conversationIdentifier : nil;

    if (root.routerTransitionInFlight) {
        // Notification transitions are never allowed to evict an older queued
        // user request merely to report admission to SpringBoard.
        BOOL protectedRequestPending = NO;
        for (NSDictionary<NSString *, id> *request in
                root.pendingOpenRequests) {
            BOOL internalReplay =
                [request[@"internalReplacementReplay"] boolValue];
            MFSmallWindowRequestSource queuedSource =
                (MFSmallWindowRequestSource)
                    [request[@"source"] unsignedIntegerValue];
            if (internalReplay || queuedSource !=
                    MFSmallWindowRequestSourceNotificationAction) {
                protectedRequestPending = YES;
                break;
            }
        }
        if (protectedRequestPending) {
            return NO;
        }
        [root routeOpenBundleIdentifier:normalized
                             fromSource:MFSmallWindowRequestSourceNotificationAction
                 conversationIdentifier:admittedConversationIdentifier];
        return YES;
    }

    MFSmallWindowSessionSelectionPlan *plan =
        [root.sessionRegistry selectionPlanForBundleIdentifier:normalized
                                                        atDate:[NSDate date]];
    if (plan.kind == MFSmallWindowSessionSelectionRejected) {
        NSLog(@"[MeiFlow] notification-small-window stage=preflight-rejected section=%@ reason=%@",
              normalized,
              plan.rejectionReason ?: @"");
        return NO;
    }
    [root routeOpenBundleIdentifier:normalized
                         fromSource:MFSmallWindowRequestSourceNotificationAction
             conversationIdentifier:admittedConversationIdentifier];
    return YES;
}

- (NSString *)launcherIntentDeferralReason {
    NSAssert(NSThread.isMainThread,
             @"Launcher intent state must be read on the main thread.");
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    if (root == nil) {
        return @"router-unavailable";
    }
    if (root.routerTransitionInFlight) {
        return @"router-transition";
    }
    if (root.lockStateRecoveryInFlight) {
        return @"lock-recovery-in-flight";
    }
    if (root.lockStateRecoveryWitnessArmed) {
        return @"lock-recovery-witness";
    }
    return @"";
}

- (void)capturePendingLauncherIntentForBundleIdentifier:
            (NSString *)bundleIdentifier
                                              fromSource:
            (MFSmallWindowRequestSource)source
                                          miniAnchorSide:
            (MFSmallWindowMiniAnchorSide)side
                                         anchorSideValid:
            (BOOL)anchorSideValid
                                                  reason:
            (NSString *)reason {
    NSAssert(NSThread.isMainThread,
             @"Launcher intent capture must run on the main thread.");
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    if (root == nil || bundleIdentifier.length == 0) {
        return;
    }
    root.pendingLauncherIntentGeneration += 1;
    root.pendingLauncherIntent = @{
        @"bundleIdentifier": bundleIdentifier,
        @"source": @(source),
        @"anchorSide": @(side),
        @"anchorSideValid": @(anchorSideValid),
        @"capturedAt": [NSDate date],
        @"intentGeneration": @(root.pendingLauncherIntentGeneration)
    };
    NSLog(@"[MeiFlow] small-window launcher-intent event=captured generation=%lu bundle=%@ source=%@ anchorSide=%@ anchorSideValid=%d reason=%@ latestWins=1 sceneMutation=0",
          (unsigned long)root.pendingLauncherIntentGeneration,
          bundleIdentifier,
          MFSmallWindowRequestSourceName(source),
          side == MFSmallWindowMiniAnchorSideLeft ? @"left" : @"right",
          anchorSideValid,
          reason ?: @"");
}

- (void)drainPendingLauncherIntentForReason:(NSString *)reason {
    NSAssert(NSThread.isMainThread,
             @"Launcher intent drain must run on the main thread.");
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    if (root == nil) {
        return;
    }
    root.pendingLauncherIntentDrainScheduled = NO;
    NSDictionary<NSString *, id> *intent = root.pendingLauncherIntent;
    if (intent == nil) {
        return;
    }

    NSString *bundleIdentifier =
        [intent[@"bundleIdentifier"] isKindOfClass:NSString.class] ?
            intent[@"bundleIdentifier"] : @"";
    NSNumber *sourceValue =
        [intent[@"source"] isKindOfClass:NSNumber.class] ?
            intent[@"source"] : nil;
    NSNumber *sideValue =
        [intent[@"anchorSide"] isKindOfClass:NSNumber.class] ?
            intent[@"anchorSide"] : nil;
    NSNumber *anchorValidValue =
        [intent[@"anchorSideValid"] isKindOfClass:NSNumber.class] ?
            intent[@"anchorSideValid"] : nil;
    MFSmallWindowRequestSource source =
        (MFSmallWindowRequestSource)sourceValue.unsignedIntegerValue;
    MFSmallWindowMiniAnchorSide side =
        (MFSmallWindowMiniAnchorSide)sideValue.integerValue;
    BOOL anchorSideValid = anchorValidValue.boolValue;
    NSDate *capturedAt = [intent[@"capturedAt"] isKindOfClass:NSDate.class] ?
        intent[@"capturedAt"] : nil;
    NSTimeInterval age = capturedAt == nil ? DBL_MAX :
        -[capturedAt timeIntervalSinceNow];
    BOOL shapeValid = bundleIdentifier.length > 0 && sourceValue != nil &&
        sideValue != nil && anchorValidValue != nil &&
        (side == MFSmallWindowMiniAnchorSideLeft ||
         side == MFSmallWindowMiniAnchorSideRight) &&
        source <= MFSmallWindowRequestSourceFloatingOrb;
    BOOL smallWindowEnabled = MFSmallWindowPreferenceBool(
        @"SmallWindowEnabled", YES);
    BOOL sourceEnabled = source == MFSmallWindowRequestSourceFloatingOrb ?
        MFSmallWindowPreferenceBool(@"FloatingOrbEnabled", YES) :
        (source == MFSmallWindowRequestSourceEdgeGesture ?
            MFSmallWindowPreferenceBool(@"EdgeGestureEnabled", YES) : YES);
    BOOL expired = age > MFLauncherIntentMaximumAgeSeconds;
    if (!shapeValid || !smallWindowEnabled || !sourceEnabled || expired) {
        root.pendingLauncherIntent = nil;
        NSLog(@"[MeiFlow] small-window launcher-intent event=cancelled-permanent generation=%@ bundle=%@ source=%@ trigger=%@ shapeValid=%d smallWindowEnabled=%d sourceEnabled=%d expired=%d ageMs=%.0f latestWins=1 sceneMutation=0",
              intent[@"intentGeneration"] ?: @0,
              bundleIdentifier,
              sourceValue == nil ? @"invalid" :
                  MFSmallWindowRequestSourceName(source),
              reason ?: @"",
              shapeValid,
              smallWindowEnabled,
              sourceEnabled,
              expired,
              age * 1000.0);
        return;
    }

    NSString *deferralReason = [root launcherIntentDeferralReason];
    if (deferralReason.length > 0) {
        NSLog(@"[MeiFlow] small-window launcher-intent event=drain-deferred generation=%@ reason=%@ trigger=%@ ageMs=%.0f latestWins=1 sceneMutation=0",
              intent[@"intentGeneration"] ?: @0,
              deferralReason,
              reason ?: @"",
              age * 1000.0);
        return;
    }

    NSString *lockRoute = nil;
    MFSystemLockStateResolution lockState =
        MFResolveSystemLockState(&lockRoute);
    NSDictionary<NSString *, id> *overlayDetails = nil;
    BOOL overlayBlocksLauncher = MFSystemOverlayBlocksLauncherInput(
        lockState == MFSystemLockStateResolutionUnlocked,
        &overlayDetails);
    BOOL transientBlocked =
        lockState != MFSystemLockStateResolutionUnlocked ||
        root.switcherVisualOcclusionActive || overlayBlocksLauncher;
    if (transientBlocked) {
        NSLog(@"[MeiFlow] small-window launcher-intent event=deferred-transient generation=%@ bundle=%@ source=%@ trigger=%@ lockState=%@ lockRoute=%@ switcherOccluded=%d overlayBlocksLauncher=%d overlayRoute=%@ ageMs=%.0f latestWins=1 sceneMutation=0",
              intent[@"intentGeneration"] ?: @0,
              bundleIdentifier,
              MFSmallWindowRequestSourceName(source),
              reason ?: @"",
              MFSystemLockStateResolutionName(lockState),
              lockRoute ?: @"",
              root.switcherVisualOcclusionActive,
              overlayBlocksLauncher,
              overlayDetails[@"route"] ?: @"",
              age * 1000.0);
        [root schedulePendingLauncherIntentDrainForReason:
            @"transient-environment-recheck"];
        return;
    }

    MFMainDisplayOrientationResolutionState orientation =
        MFResolveMainDisplayOrientation(NULL);
    if (source == MFSmallWindowRequestSourceEdgeGesture &&
        orientation != MFMainDisplayOrientationResolutionStatePortrait) {
        anchorSideValid = NO;
    }
    root.pendingLauncherIntent = nil;
    NSLog(@"[MeiFlow] small-window launcher-intent event=drained generation=%@ bundle=%@ source=%@ trigger=%@ anchorSide=%@ anchorSideValid=%d orientation=%@ latestWins=1 sceneMutation=0",
          intent[@"intentGeneration"] ?: @0,
          bundleIdentifier,
          MFSmallWindowRequestSourceName(source),
          reason ?: @"",
          side == MFSmallWindowMiniAnchorSideLeft ? @"left" : @"right",
          anchorSideValid,
          MFMainDisplayOrientationResolutionStateName(orientation));
    [root routeLauncherSelectionBundleIdentifier:bundleIdentifier
                                      fromSource:source
                                  miniAnchorSide:side
                                 anchorSideValid:anchorSideValid
                                         attempt:0];
}

- (void)schedulePendingLauncherIntentDrainForReason:(NSString *)reason {
    NSAssert(NSThread.isMainThread,
             @"Launcher intent drain scheduling must run on the main thread.");
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    if (root == nil || root.pendingLauncherIntent == nil ||
        root.pendingLauncherIntentDrainScheduled) {
        return;
    }
    root.pendingLauncherIntentDrainScheduled = YES;
    NSUInteger generation = root.pendingLauncherIntentGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFLauncherIntentRecheckInterval * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        root.pendingLauncherIntentDrainScheduled = NO;
        if (root.pendingLauncherIntent == nil ||
            root.pendingLauncherIntentGeneration != generation) {
            if (root.pendingLauncherIntent != nil) {
                [root schedulePendingLauncherIntentDrainForReason:
                    @"newer-intent-recheck"];
            }
            return;
        }
        [root drainPendingLauncherIntentForReason:
            reason.length > 0 ? reason : @"scheduled-recheck"];
    });
}

- (void)routeLauncherSelectionBundleIdentifier:(NSString *)bundleIdentifier
                                      fromSource:(MFSmallWindowRequestSource)source
                                  miniAnchorSide:(MFSmallWindowMiniAnchorSide)side
                                 anchorSideValid:(BOOL)anchorSideValid
                                         attempt:(NSUInteger)attempt {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self routeLauncherSelectionBundleIdentifier:bundleIdentifier
                                                fromSource:source
                                            miniAnchorSide:side
                                           anchorSideValid:anchorSideValid
                                                   attempt:attempt];
        });
        return;
    }
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    if (root == nil || bundleIdentifier.length == 0) {
        return;
    }
    NSString *deferralReason = [root launcherIntentDeferralReason];
    if (deferralReason.length > 0) {
        [root capturePendingLauncherIntentForBundleIdentifier:bundleIdentifier
                                                   fromSource:source
                                               miniAnchorSide:side
                                              anchorSideValid:anchorSideValid
                                                       reason:deferralReason];
        MFSmallWindowService *transitionWorker =
            root.workersByBundle[
                root.routerTransitionBundleIdentifier ?: @""];
        if (transitionWorker.keepAliveCloseInFlight) {
            transitionWorker.keepAliveCloseSupersededByLauncher = YES;
            [transitionWorker recordReportEvent:
                @"keepalive-close-superseded-by-launcher"
                                      details:@{
                @"replacementBundleIdentifier": bundleIdentifier,
                @"presenterReleaseRequiredBeforeRouterUnlock": @YES
            }
                                     terminal:NO];
        }
        return;
    }
    if (!anchorSideValid ||
        source != MFSmallWindowRequestSourceEdgeGesture) {
        [root openBundleIdentifier:bundleIdentifier fromSource:source];
        return;
    }

    // Selecting an already-floating App is a role/focus request, never a
    // Workspace-full shrink.  Only an exact current Workspace foreground App
    // consumes the corner side as its target Mini anchor.
    MFSmallWindowSessionRecord *existing =
        [root.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
    if (existing.presentation != MFSmallWindowSessionPresentationNone) {
        [root openBundleIdentifier:bundleIdentifier fromSource:source];
        return;
    }

    NSString *frontmostBundleIdentifier = @"";
    MFFrontmostApplicationResolutionState frontmostState =
        MFResolveFrontmostApplication(&frontmostBundleIdentifier, NULL);
    frontmostBundleIdentifier = frontmostBundleIdentifier ?: @"";
    if (frontmostState == MFFrontmostApplicationResolutionStateUnresolved) {
        if (attempt < 5) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                         (int64_t)(0.04 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                [root routeLauncherSelectionBundleIdentifier:bundleIdentifier
                                                    fromSource:source
                                                miniAnchorSide:side
                                               anchorSideValid:YES
                                                       attempt:attempt + 1];
            });
        } else {
            NSLog(@"[MeiFlow] small-window router stage=launcher-owner-unresolved-failed-closed bundle=%@ side=%@",
                  bundleIdentifier,
                  side == MFSmallWindowMiniAnchorSideLeft ? @"left" : @"right");
        }
        return;
    }
    if (frontmostState == MFFrontmostApplicationResolutionStateApplication &&
        [frontmostBundleIdentifier isEqualToString:bundleIdentifier]) {
        [root routeFullscreenShrinkBundleIdentifier:bundleIdentifier
                                         anchorSide:side];
        return;
    }
    [root openBundleIdentifier:bundleIdentifier fromSource:source];
}

- (void)shrinkFullscreenBundleIdentifier:(NSString *)bundleIdentifier
                         toMiniAnchorSide:(MFSmallWindowMiniAnchorSide)side {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self shrinkFullscreenBundleIdentifier:bundleIdentifier
                                  toMiniAnchorSide:side];
        });
        return;
    }
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    [root routeFullscreenShrinkBundleIdentifier:bundleIdentifier
                                     anchorSide:side];
}

- (void)routeFullscreenShrinkBundleIdentifier:(NSString *)bundleIdentifier
                                   anchorSide:(MFSmallWindowMiniAnchorSide)side {
    if (!self.routerMode || bundleIdentifier.length == 0) {
        return;
    }
    if (self.routerTransitionInFlight) {
        [self enqueueLatestPendingOpenRequest:@{
            @"bundleIdentifier": bundleIdentifier,
            @"source": @(MFSmallWindowRequestSourceEdgeGesture),
            @"routeKind": @"fullscreen-shrink",
            @"anchorSide": @(side)
        }];
        return;
    }

    MFSmallWindowSessionRecord *interactive =
        self.sessionRegistry.interactiveRecord;
    MFSmallWindowSessionRecord *mounted = self.sessionRegistry.mountedRecord;
    if (interactive != nil && mounted != nil) {
        NSDictionary<NSString *, id> *homeDetails = nil;
        BOOL issued = MFReturnToHomeScreenWithCompletion(nil, &homeDetails);
        NSLog(@"[MeiFlow] small-window router stage=fullscreen-shrink-capacity-full bundle=%@ homeIssued=%@ details=%@",
              bundleIdentifier, issued ? @"yes" : @"no", homeDetails ?: @{});
        return;
    }

    if (interactive != nil && mounted == nil) {
        MFSmallWindowService *interactiveWorker =
            self.workersByBundle[interactive.bundleIdentifier];
        [interactiveWorker.context.presenter clearPendingMiniAnchorOverride];
        NSError *demotionError = nil;
        if (![self demoteRecordToMini:interactive error:&demotionError]) {
            NSDictionary<NSString *, id> *homeDetails = nil;
            MFReturnToHomeScreenWithCompletion(nil, &homeDetails);
            NSLog(@"[MeiFlow] small-window router stage=fullscreen-shrink-demotion-failed bundle=%@ error=%@ home=%@",
                  bundleIdentifier, demotionError, homeDetails ?: @{});
            return;
        }
        self.pendingOpeningDemotedBundleIdentifier =
            interactive.bundleIdentifier;
    } else if (interactive == nil && mounted == nil) {
        self.pendingInitialMiniBundleIdentifier = bundleIdentifier;
        self.pendingInitialMiniAnchorSide = side;
    }

    [self routeOpenBundleIdentifier:bundleIdentifier
                         fromSource:MFSmallWindowRequestSourceEdgeGesture];
}

- (BOOL)demoteRecordToMini:(MFSmallWindowSessionRecord *)record
                      error:(NSError **)error {
    if (record == nil) {
        return YES;
    }
    MFSmallWindowService *worker = self.workersByBundle[record.bundleIdentifier];
    MFSmallWindowSessionContext *context = worker.context;
    MFSmallWindowCoordinator *coordinator =
        (MFSmallWindowCoordinator *)context.coordinator;
    if (worker == nil || coordinator == nil || context.presenter == nil ||
        ![context matchesBundleIdentifier:record.bundleIdentifier]) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:
                MFSmallWindowSessionRegistryErrorDomain
                                         code:101
                                     userInfo:@{
                NSLocalizedDescriptionKey:
                    @"Large session has no matching immutable worker context."
            }];
        }
        return NO;
    }
    if (coordinator.state != MFSmallWindowStateLightweight) {
        if (coordinator.state == MFSmallWindowStateMini) {
            return [self validateFloatingContractForWorker:worker
                    expectedPresentation:MFSmallWindowSessionPresentationMini
                         requireSettled:YES
                             diagnostics:NULL
                                    error:error];
        }
        if (error != NULL) {
            *error = [NSError errorWithDomain:
                MFSmallWindowSessionRegistryErrorDomain
                                         code:102
                                     userInfo:@{
                NSLocalizedDescriptionKey:
                    @"Only a stable Lightweight session can be mounted as Mini."
            }];
        }
        return NO;
    }
    NSError *sourceContractError = nil;
    NSDictionary<NSString *, id> *sourceContract = nil;
    if (![self validateFloatingContractForWorker:worker
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:&sourceContract
                            error:&sourceContractError]) {
        [worker recordReportEvent:@"large-demotion-source-contract-rejected"
                          details:@{
            @"error": sourceContractError.localizedDescription ?: @"",
            @"contract": sourceContract ?: @{}
        }
                         terminal:NO];
        if (error != NULL) {
            *error = sourceContractError;
        }
        [self requestCloseWorker:worker
                          reason:@"large-demotion-source-contract-invalid"];
        return NO;
    }
    // Programmatic replacement has no user-latched white-bar endpoint. Clear
    // any stale one-shot Shell override so the presenter chooses its normal
    // nearest/default mounted side. White-bar initiated exchange bypasses this
    // helper and therefore preserves the Shell's current pending side.
    [context.presenter clearPendingMiniAnchorOverride];
    NSError *demotionError = nil;
    if (![coordinator minimizeWithError:&demotionError]) {
        if (error != NULL) {
            *error = demotionError;
        }
        return NO;
    }
    NSDictionary<NSString *, id> *targetContract = nil;
    NSError *targetContractError = nil;
    BOOL targetCommitted = [self synchronizeRecordForWorker:worker
            presentation:MFSmallWindowSessionPresentationMini] &&
        [self validateFloatingContractForWorker:worker
            expectedPresentation:MFSmallWindowSessionPresentationMini
                 requireSettled:YES
                     diagnostics:&targetContract
                            error:&targetContractError];
    if (!targetCommitted) {
        NSError *rollbackError = nil;
        BOOL presenterRestored = [coordinator
            restoreLightweightWithError:&rollbackError];
        BOOL registryRestored = presenterRestored &&
            [self synchronizeRecordForWorker:worker
                presentation:MFSmallWindowSessionPresentationLightweight] &&
            [self validateFloatingContractForWorker:worker
                expectedPresentation:
                    MFSmallWindowSessionPresentationLightweight
                     requireSettled:YES
                         diagnostics:NULL
                                error:&rollbackError];
        [worker recordReportEvent:
            (registryRestored ? @"large-demotion-registry-rolled-back" :
                                @"large-demotion-registry-fail-closed")
                          details:@{
            @"rollbackError": rollbackError.localizedDescription ?: @"",
            @"targetError": targetContractError.localizedDescription ?: @"",
            @"targetContract": targetContract ?: @{},
            @"presenterRestored": @(presenterRestored),
            @"stableLightweightRestored": @(registryRestored)
        }
                         terminal:NO];
        if (!registryRestored) {
            [self requestCloseWorker:worker
                              reason:@"registry-presentation-sync-failed"];
        }
        if (error != NULL) {
            *error = targetContractError ?: rollbackError;
        }
        return NO;
    }
    [worker recordReportEvent:@"session-registry-demoted-before-focus"
                      details:@{ @"bundleIdentifier": record.bundleIdentifier }
                     terminal:NO];
    return YES;
}

- (BOOL)exchangeInteractiveRecord:(MFSmallWindowSessionRecord *)interactiveRecord
                withMountedRecord:(MFSmallWindowSessionRecord *)mountedRecord
 preserveInteractivePendingAnchor:(BOOL)preserveInteractivePendingAnchor
                         error:(NSError **)error {
    MFSmallWindowService *interactiveWorker =
        self.workersByBundle[interactiveRecord.bundleIdentifier];
    MFSmallWindowService *mountedWorker =
        self.workersByBundle[mountedRecord.bundleIdentifier];
    MFSmallWindowCoordinator *interactiveCoordinator =
        interactiveWorker.context.coordinator;
    MFSmallWindowCoordinator *mountedCoordinator = mountedWorker.context.coordinator;
    if (interactiveWorker == nil || mountedWorker == nil ||
        interactiveRecord.sessionContext != interactiveWorker.context ||
        mountedRecord.sessionContext != mountedWorker.context ||
        interactiveRecord.isTransitionInFlight ||
        mountedRecord.isTransitionInFlight ||
        interactiveWorker.context.presenter == nil ||
        mountedWorker.context.presenter == nil ||
        interactiveCoordinator.state != MFSmallWindowStateLightweight ||
        (mountedCoordinator.state != MFSmallWindowStateMini &&
         mountedCoordinator.state != MFSmallWindowStateEdgeHidden) ||
        interactiveWorker.context.surfaceLease.owner !=
            MFSmallWindowSurfaceOwnerMeiFlowFloating ||
        mountedWorker.context.surfaceLease.owner !=
            MFSmallWindowSurfaceOwnerMeiFlowFloating ||
        interactiveWorker.context.surfaceLease.transferPhase !=
            MFSmallWindowSurfaceTransferPhaseIdle ||
        mountedWorker.context.surfaceLease.transferPhase !=
            MFSmallWindowSurfaceTransferPhaseIdle) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:MFSmallWindowSessionRegistryErrorDomain
                                         code:110
                                     userInfo:@{NSLocalizedDescriptionKey:
                @"Role exchange requires two stable floating owners."}];
        }
        return NO;
    }

    BOOL mountedWasEdgeHidden =
        mountedCoordinator.state == MFSmallWindowStateEdgeHidden;
    MFSmallWindowSessionPresentation mountedSourcePresentation =
        mountedWasEdgeHidden ? MFSmallWindowSessionPresentationEdgeHidden :
            MFSmallWindowSessionPresentationMini;
    NSError *sourceContractError = nil;
    NSDictionary<NSString *, id> *interactiveSourceContract = nil;
    NSDictionary<NSString *, id> *mountedSourceContract = nil;
    BOOL sourceContractsValid =
        [self validateFloatingContractForWorker:interactiveWorker
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:&interactiveSourceContract
                            error:&sourceContractError] &&
        [self validateFloatingContractForWorker:mountedWorker
            expectedPresentation:mountedSourcePresentation
                 requireSettled:YES
                     diagnostics:&mountedSourceContract
                            error:&sourceContractError];
    if (!sourceContractsValid) {
        if (error != NULL) {
            *error = sourceContractError;
        }
        [interactiveWorker recordReportEvent:
            @"role-exchange-source-contract-rejected"
                                      details:@{
            @"error": sourceContractError.localizedDescription ?: @"",
            @"interactiveContract": interactiveSourceContract ?: @{},
            @"mountedContract": mountedSourceContract ?: @{}
        }
                                     terminal:NO];
        [self requestCloseWorker:interactiveWorker
                          reason:@"role-exchange-source-contract-invalid"];
        [self requestCloseWorker:mountedWorker
                          reason:@"role-exchange-source-contract-invalid"];
        return NO;
    }
    BOOL (^restoreSourcePresentations)(NSError **) =
        ^BOOL(NSError **rollbackError) {
        NSError *localError = nil;
        BOOL interactiveRestored = YES;
        if (interactiveCoordinator.state == MFSmallWindowStateEdgeHidden) {
            interactiveRestored = [interactiveCoordinator
                restoreMinimizedWithError:&localError];
        }
        if (interactiveRestored &&
            interactiveCoordinator.state == MFSmallWindowStateMini) {
            interactiveRestored = [interactiveCoordinator
                restoreLightweightWithError:&localError];
        }
        interactiveRestored = interactiveRestored &&
            interactiveCoordinator.state == MFSmallWindowStateLightweight;

        BOOL mountedRestored = YES;
        if (mountedSourcePresentation ==
                MFSmallWindowSessionPresentationMini) {
            if (mountedCoordinator.state == MFSmallWindowStateEdgeHidden) {
                mountedRestored = [mountedCoordinator
                    restoreMinimizedWithError:&localError];
            } else if (mountedCoordinator.state ==
                    MFSmallWindowStateLightweight) {
                mountedRestored = [mountedCoordinator
                    minimizeWithError:&localError];
            }
            mountedRestored = mountedRestored &&
                mountedCoordinator.state == MFSmallWindowStateMini;
        } else {
            if (mountedCoordinator.state == MFSmallWindowStateLightweight) {
                mountedRestored = [mountedCoordinator
                    minimizeWithError:&localError];
            }
            if (mountedRestored && mountedCoordinator.state ==
                    MFSmallWindowStateMini) {
                mountedRestored = [mountedCoordinator
                    hideAtEdgeWithError:&localError];
            }
            mountedRestored = mountedRestored &&
                mountedCoordinator.state == MFSmallWindowStateEdgeHidden;
        }

        BOOL stable = interactiveRestored && mountedRestored &&
            [self validateFloatingContractForWorker:interactiveWorker
                expectedPresentation:
                    MFSmallWindowSessionPresentationLightweight
                     requireSettled:YES
                         diagnostics:NULL
                                error:&localError] &&
            [self validateFloatingContractForWorker:mountedWorker
                expectedPresentation:mountedSourcePresentation
                     requireSettled:YES
                         diagnostics:NULL
                                error:&localError];
        if (!stable && rollbackError != NULL) {
            *rollbackError = localError ?: [NSError errorWithDomain:
                MFSmallWindowSessionRegistryErrorDomain
                                                       code:122
                                                   userInfo:@{
                NSLocalizedDescriptionKey:
                    @"Role exchange could not restore both exact source contracts."
            }];
        }
        return stable;
    };
    NSError *transitionError = nil;
    if (mountedWasEdgeHidden &&
        ![mountedCoordinator restoreMinimizedWithError:&transitionError]) {
        if (error != NULL) *error = transitionError;
        return NO;
    }
    if (!preserveInteractivePendingAnchor) {
        BOOL targetSideLeft =
            [mountedWorker.context.presenter isMiniAnchoredLeft];
        [interactiveWorker.context.presenter
            setNextMiniAnchorOnLeft:targetSideLeft];
    }
    if (![interactiveCoordinator minimizeWithError:&transitionError]) {
        NSError *rollbackError = nil;
        BOOL rolledBack = restoreSourcePresentations(&rollbackError);
        if (!rolledBack) {
            [self requestCloseWorker:interactiveWorker
                              reason:@"role-exchange-source-rollback-failed"];
            [self requestCloseWorker:mountedWorker
                              reason:@"role-exchange-source-rollback-failed"];
        }
        if (error != NULL) *error = transitionError ?: rollbackError;
        return NO;
    }
    if (![mountedCoordinator restoreLightweightWithError:&transitionError]) {
        NSError *rollbackError = nil;
        BOOL rolledBack = restoreSourcePresentations(&rollbackError);
        if (error != NULL) *error = transitionError ?: rollbackError;
        if (!rolledBack) {
            [self requestCloseWorker:interactiveWorker
                              reason:@"role-exchange-source-rollback-failed"];
            [self requestCloseWorker:mountedWorker
                              reason:@"role-exchange-source-rollback-failed"];
        }
        return NO;
    }

    NSError *registryError = nil;
    BOOL committed = [self.sessionRegistry
        exchangeInteractiveRecord:interactiveRecord
                 withMountedRecord:mountedRecord
                      focusedAtDate:[NSDate date]
                              error:&registryError];
    if (!committed) {
        NSError *rollbackError = nil;
        BOOL rolledBack = restoreSourcePresentations(&rollbackError);
        if (!rolledBack) {
            [self requestCloseWorker:interactiveWorker
                              reason:@"role-exchange-source-rollback-failed"];
            [self requestCloseWorker:mountedWorker
                              reason:@"role-exchange-source-rollback-failed"];
        }
        if (error != NULL) *error = registryError ?: rollbackError;
        return NO;
    }
    NSError *focusError = nil;
    BOOL focused = [mountedWorker.context.presenter
        bringPresentationToFrontWithError:&focusError];
    NSDictionary<NSString *, id> *interactiveTargetContract = nil;
    NSDictionary<NSString *, id> *mountedTargetContract = nil;
    NSError *targetContractError = nil;
    BOOL targetContractsValid = focused &&
        [self validateFloatingContractForWorker:interactiveWorker
            expectedPresentation:MFSmallWindowSessionPresentationMini
                 requireSettled:YES
                     diagnostics:&interactiveTargetContract
                            error:&targetContractError] &&
        [self validateFloatingContractForWorker:mountedWorker
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:&mountedTargetContract
                            error:&targetContractError];
    if (targetContractsValid) {
        return YES;
    }

    NSError *mountedRollbackError = nil;
    NSError *interactiveRollbackError = nil;
    BOOL mountedUIRolledBack = [mountedCoordinator
        minimizeWithError:&mountedRollbackError];
    if (mountedUIRolledBack && mountedWasEdgeHidden) {
        mountedUIRolledBack = [mountedCoordinator
            hideAtEdgeWithError:&mountedRollbackError];
    }
    BOOL interactiveUIRolledBack = [interactiveCoordinator
        restoreLightweightWithError:&interactiveRollbackError];
    NSError *registryRollbackError = nil;
    BOOL registryRolledBack = mountedUIRolledBack &&
        interactiveUIRolledBack &&
        [self.sessionRegistry exchangeInteractiveRecord:mountedRecord
                                       withMountedRecord:interactiveRecord
                                            focusedAtDate:[NSDate date]
                                                    error:&registryRollbackError];
    if (registryRolledBack && mountedWasEdgeHidden) {
        registryRolledBack = [self.sessionRegistry updateRecord:mountedRecord
            presentation:MFSmallWindowSessionPresentationEdgeHidden
                   error:&registryRollbackError];
    }
    BOOL stableRollback = registryRolledBack &&
        [self validateFloatingContractForWorker:interactiveWorker
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:NULL
                            error:&registryRollbackError] &&
        [self validateFloatingContractForWorker:mountedWorker
            expectedPresentation:mountedSourcePresentation
                 requireSettled:YES
                     diagnostics:NULL
                            error:&registryRollbackError];
    [interactiveWorker recordReportEvent:
        (stableRollback ? @"role-exchange-contract-rolled-back" :
                          @"role-exchange-contract-fail-closed")
                                  details:@{
        @"focusError": focusError.localizedDescription ?: @"",
        @"targetError": targetContractError.localizedDescription ?: @"",
        @"interactiveTargetContract": interactiveTargetContract ?: @{},
        @"mountedTargetContract": mountedTargetContract ?: @{},
        @"mountedUIRolledBack": @(mountedUIRolledBack),
        @"interactiveUIRolledBack": @(interactiveUIRolledBack),
        @"registryRolledBack": @(registryRolledBack),
        @"rollbackError": registryRollbackError.localizedDescription ?: @""
    }
                                 terminal:NO];
    if (!stableRollback) {
        [self requestCloseWorker:interactiveWorker
                          reason:@"role-exchange-contract-failed"];
        [self requestCloseWorker:mountedWorker
                          reason:@"role-exchange-contract-failed"];
    }
    if (error != NULL) {
        *error = targetContractError ?: focusError ?: registryRollbackError ?:
            mountedRollbackError ?: interactiveRollbackError;
    }
    return NO;
}

- (void)stageNotificationConversationIdentifier:
        (NSString *)conversationIdentifier
                                         forWorker:
        (MFSmallWindowService *)worker {
    if (!self.routerMode || worker == nil ||
        conversationIdentifier.length == 0 ||
        !MFSmallWindowConversationHandleExists(
            worker.context.bundleIdentifier, conversationIdentifier)) {
        return;
    }
    MFSmallWindowSessionContext *context = worker.context;
    context.pendingNotificationConversationIdentifier = conversationIdentifier;
    context.notificationConversationActivationGeneration += 1;
    NSUInteger generation =
        context.notificationConversationActivationGeneration;
    MFSmallWindowCoordinator *coordinator = context.coordinator;
    NSError *contractError = nil;
    BOOL stableLightweight = coordinator != nil &&
        coordinator.state == MFSmallWindowStateLightweight &&
        !context.isTransitionInFlight &&
        [self validateFloatingContractForWorker:worker
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:NULL
                            error:&contractError];
    NSLog(@"[MeiFlow] notification-conversation event=intent-staged bundle=%@ generation=%lu stableLightweight=%d deferred=%d identityLogged=0 opaqueHandleLogged=0 systemActionExecuted=0 exactConversationRouted=0",
          context.bundleIdentifier,
          (unsigned long)generation,
          stableLightweight,
          !stableLightweight);
    if (stableLightweight) {
        [self attemptNotificationConversationActivationForWorker:worker
                                                     opaqueHandle:
                conversationIdentifier
                                                        generation:generation
                                                           attempt:0];
    }
}

- (void)attemptNotificationConversationActivationForWorker:
        (MFSmallWindowService *)worker
                                               opaqueHandle:
        (NSString *)opaqueHandle
                                                  generation:
        (NSUInteger)generation
                                                     attempt:
        (NSUInteger)attempt {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        __weak MFSmallWindowService *weakWorker = worker;
        NSString *handleCopy = [opaqueHandle copy];
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf attemptNotificationConversationActivationForWorker:
                    weakWorker
                                                         opaqueHandle:handleCopy
                                                            generation:generation
                                                               attempt:attempt];
        });
        return;
    }
    MFSmallWindowSessionContext *context = worker.context;
    NSString *bundleIdentifier = context.bundleIdentifier;
    MFSmallWindowSessionRecord *record =
        [self.sessionRegistry recordForBundleIdentifier:
            bundleIdentifier];
    NSError *contractError = nil;
    BOOL sameIntent = self.routerMode && worker != nil &&
        self.workersByBundle[bundleIdentifier] == worker &&
        record.sessionContext == context &&
        context.notificationConversationActivationGeneration == generation &&
        [context.pendingNotificationConversationIdentifier
            isEqualToString:opaqueHandle];
    BOOL stableLightweight = sameIntent &&
        context.coordinator.state == MFSmallWindowStateLightweight &&
        !context.isTransitionInFlight && !record.isTransitionInFlight &&
        [self validateFloatingContractForWorker:worker
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:NULL
                            error:&contractError];
    if (!stableLightweight) {
        if (sameIntent) {
            context.pendingNotificationConversationIdentifier = nil;
        }
        NSLog(@"[MeiFlow] notification-conversation event=activation-cancelled bundle=%@ generation=%lu attempt=%lu sameIntent=%d stableLightweight=0 reason=owner-contract-changed identityLogged=0 opaqueHandleLogged=0 systemActionExecuted=0 exactConversationRouted=0",
              bundleIdentifier,
              (unsigned long)generation,
              (unsigned long)attempt,
              sameIntent);
        return;
    }

    NSDictionary<NSString *, id> *snapshot =
        MFSmallWindowConversationSnapshot(bundleIdentifier);
    NSArray *items = [snapshot[@"items"] isKindOfClass:NSArray.class] ?
        snapshot[@"items"] : @[];
    BOOL rebindComplete = [snapshot[@"rebindComplete"] boolValue];
    BOOL generationReady =
        [snapshot[@"processGeneration"] isKindOfClass:NSString.class] &&
        [snapshot[@"processGeneration"] length] == 36;
    BOOL revisionReady =
        [snapshot[@"revision"] unsignedLongLongValue] > 0;
    BOOL liveNotificationChallenge =
        MFSmallWindowBundleUsesLiveNotificationChallenge(bundleIdentifier);
    BOOL handlePresent = NO;
    BOOL selected = NO;
    if (liveNotificationChallenge) {
        handlePresent = [MFPlatformQuickReplyTransport
            notificationIdentityChallengeExists:opaqueHandle
            bundleIdentifier:bundleIdentifier];
    } else {
        for (id candidate in items) {
            NSDictionary *item =
                [candidate isKindOfClass:NSDictionary.class] ?
                    candidate : nil;
            if ([item[@"opaqueHandle"] isEqualToString:opaqueHandle]) {
                handlePresent = YES;
                selected = [item[@"selected"] boolValue];
                break;
            }
        }
    }
    if (!liveNotificationChallenge && rebindComplete && generationReady &&
        revisionReady && handlePresent && selected) {
        context.pendingNotificationConversationIdentifier = nil;
        NSLog(@"[MeiFlow] notification-conversation event=activation-completed bundle=%@ generation=%lu attempt=%lu disposition=already-selected acknowledged=1 success=1 identityLogged=0 opaqueHandleLogged=0 systemActionExecuted=0 exactConversationRouted=1",
              bundleIdentifier,
              (unsigned long)generation,
              (unsigned long)attempt);
        return;
    }

    if (rebindComplete && generationReady && revisionReady && handlePresent) {
        __weak typeof(self) weakSelf = self;
        __weak MFSmallWindowService *weakWorker = worker;
        __weak MFSmallWindowSessionContext *weakContext = context;
        MFPlatformQuickReplyActivationCompletion completion =
            ^(NSString *completedRequestIdentifier,
                         BOOL acknowledged,
                         BOOL success,
                         NSString *reasonCode) {
                __strong typeof(weakSelf) self = weakSelf;
                MFSmallWindowService *callbackWorker = weakWorker;
                MFSmallWindowSessionContext *callbackContext = weakContext;
                BOOL current = self != nil && callbackWorker != nil &&
                    callbackContext != nil &&
                    self.workersByBundle[bundleIdentifier] == callbackWorker &&
                    callbackContext.notificationConversationActivationGeneration ==
                        generation &&
                    [callbackContext.pendingNotificationConversationIdentifier
                        isEqualToString:opaqueHandle];
                if (current) {
                    callbackContext.pendingNotificationConversationIdentifier = nil;
                }
                NSLog(@"[MeiFlow] notification-conversation event=activation-completed bundle=%@ generation=%lu requestPresent=%d current=%d acknowledged=%d success=%d reason=%@ identityLogged=0 opaqueHandleLogged=0 systemActionExecuted=0 exactConversationRouted=%d",
                      bundleIdentifier,
                      (unsigned long)generation,
                      completedRequestIdentifier.length > 0,
                      current,
                      acknowledged,
                      success,
                      reasonCode ?: @"",
                      current && acknowledged && success);
            };
        NSString *requestIdentifier = nil;
        if (liveNotificationChallenge) {
            requestIdentifier = [MFPlatformQuickReplyTransport
                enqueueNotificationActivationForBundleIdentifier:
                    bundleIdentifier
                challengeIdentifier:opaqueHandle
                timeToLive:
                    MFSmallWindowNotificationConversationActivationTimeToLive
                completion:completion];
        } else {
            requestIdentifier = [MFPlatformQuickReplyTransport
                enqueueActivationForBundleIdentifier:bundleIdentifier
                opaqueHandle:opaqueHandle
                timeToLive:
                    MFSmallWindowNotificationConversationActivationTimeToLive
                completion:completion];
        }
        if (requestIdentifier.length > 0) {
            NSLog(@"[MeiFlow] notification-conversation event=activation-enqueued bundle=%@ generation=%lu attempt=%lu rebindComplete=1 generationReady=1 revisionReady=1 targetPresent=1 lookupChallenge=%d selected=0 identityLogged=0 recordIDLogged=0 opaqueHandleLogged=0 tokenLogged=0 systemActionExecuted=0 exactConversationRouted=0",
                  bundleIdentifier,
                  (unsigned long)generation,
                  (unsigned long)attempt,
                  liveNotificationChallenge);
            return;
        }
    }

    if (attempt >=
            MFSmallWindowNotificationConversationActivationMaximumAttempts) {
        context.pendingNotificationConversationIdentifier = nil;
        NSLog(@"[MeiFlow] notification-conversation event=activation-timeout bundle=%@ generation=%lu attempts=%lu rebindComplete=%d generationReady=%d revisionReady=%d targetPresent=%d lookupChallenge=%d selected=%d identityLogged=0 recordIDLogged=0 opaqueHandleLogged=0 tokenLogged=0 systemActionExecuted=0 exactConversationRouted=0",
              bundleIdentifier,
              (unsigned long)generation,
              (unsigned long)(attempt + 1),
              rebindComplete,
              generationReady,
              revisionReady,
              handlePresent,
              liveNotificationChallenge,
              selected);
        return;
    }
    if (attempt == 0) {
        NSLog(@"[MeiFlow] notification-conversation event=activation-waiting bundle=%@ generation=%lu rebindComplete=%d generationReady=%d revisionReady=%d targetPresent=%d lookupChallenge=%d selected=%d maxWaitMs=%ld identityLogged=0 recordIDLogged=0 opaqueHandleLogged=0 tokenLogged=0 systemActionExecuted=0 exactConversationRouted=0",
              bundleIdentifier,
              (unsigned long)generation,
              rebindComplete,
              generationReady,
              revisionReady,
              handlePresent,
              liveNotificationChallenge,
              selected,
              (long)llround(
                MFSmallWindowNotificationConversationActivationRetryInterval *
                MFSmallWindowNotificationConversationActivationMaximumAttempts *
                1000.0));
    }
    __weak typeof(self) weakSelf = self;
    __weak MFSmallWindowService *weakWorker = worker;
    NSString *handleCopy = [opaqueHandle copy];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(
            MFSmallWindowNotificationConversationActivationRetryInterval *
            NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf attemptNotificationConversationActivationForWorker:weakWorker
                                                         opaqueHandle:handleCopy
                                                            generation:generation
                                                               attempt:attempt + 1];
    });
}

- (void)routeOpenBundleIdentifier:(NSString *)bundleIdentifier
                        fromSource:(MFSmallWindowRequestSource)source {
    [self routeOpenBundleIdentifier:bundleIdentifier
                         fromSource:source
             conversationIdentifier:nil];
}

- (void)routeOpenBundleIdentifier:(NSString *)bundleIdentifier
                        fromSource:(MFSmallWindowRequestSource)source
            conversationIdentifier:(NSString *)conversationIdentifier {
    if (bundleIdentifier.length == 0) {
        return;
    }
    if (self.routerTransitionInFlight) {
        [self enqueueLatestPendingOpenRequest:@{
            @"bundleIdentifier": bundleIdentifier,
            @"source": @(source),
            @"conversationIdentifier": conversationIdentifier ?: @""
        }];
        return;
    }

    NSString *frontmostBundleIdentifier = @"";
    MFFrontmostApplicationResolutionState frontmostState =
        MFResolveFrontmostApplication(&frontmostBundleIdentifier, NULL);
    [self reconcileWorkspaceFullRecordsForFrontmostBundleIdentifier:
                frontmostBundleIdentifier
                                               resolutionState:frontmostState
                                                        reason:
                @"open-selection-owner-reconciliation"];

    MFSmallWindowSessionSelectionPlan *plan =
        [self.sessionRegistry selectionPlanForBundleIdentifier:bundleIdentifier
                                                       atDate:[NSDate date]];
    if (plan.kind == MFSmallWindowSessionSelectionRejected) {
        NSLog(@"[MeiFlow] small-window router stage=request-rejected bundle=%@ reason=%@",
              bundleIdentifier, plan.rejectionReason);
        [self rollbackPendingOpeningDemotionWithReason:
            @"selection-plan-rejected"];
        if ([self.pendingInitialMiniBundleIdentifier
                isEqualToString:bundleIdentifier]) {
            self.pendingInitialMiniBundleIdentifier = nil;
        }
        return;
    }

    self.routerTransitionInFlight = YES;
    self.routerTransitionBundleIdentifier = bundleIdentifier;
    self.routerTransitionGeneration += 1;
    self.routerTransitionRequiresGeneration = NO;
    [self reconcileKeyboardExternalizationStateForReason:
        @"router-open-transition-started"];
    [self.launcherController setInputSuppressedForTransition:YES];

    if (plan.interactiveRecordToReplace != nil) {
        MFSmallWindowService *victim =
            self.workersByBundle[
                plan.interactiveRecordToReplace.bundleIdentifier];
        if (victim == nil || victim.context.isTransitionInFlight) {
            [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                     reason:@"replacement-worker-invalid"];
            return;
        }
        self.pendingInteractiveReplacementBundleIdentifier =
            plan.interactiveRecordToReplace.bundleIdentifier;
        [self.pendingOpenRequests insertObject:@{
            @"bundleIdentifier": bundleIdentifier,
            @"source": @(source),
            @"conversationIdentifier": conversationIdentifier ?: @"",
            @"internalReplacementReplay": @YES
        } atIndex:0];
        victim.context.transitionInFlight = YES;
        plan.interactiveRecordToReplace.transitionInFlight = YES;
        [victim closeActiveWindowWithReason:@"interactive-role-replacement"];
        return;
    }

    if (plan.requiresAtomicRoleExchange) {
        NSError *exchangeError = nil;
        if (![self exchangeInteractiveRecord:plan.interactiveRecordToMount
                           withMountedRecord:plan.existingRecord
                preserveInteractivePendingAnchor:NO
                                        error:&exchangeError]) {
            NSLog(@"[MeiFlow] small-window router stage=role-exchange-failed bundle=%@ error=%@",
                  bundleIdentifier, exchangeError);
            [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                     reason:@"role-exchange-failed"];
            return;
        }
        MFSmallWindowService *targetWorker =
            self.workersByBundle[bundleIdentifier];
        [self stageNotificationConversationIdentifier:conversationIdentifier
                                             forWorker:targetWorker];
        [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                 reason:@"roles-exchanged"];
        return;
    }

    NSError *demotionError = nil;
    if (![self demoteRecordToMini:plan.interactiveRecordToMount
                            error:&demotionError]) {
        NSLog(@"[MeiFlow] small-window router stage=large-demotion-failed bundle=%@ error=%@",
              bundleIdentifier, demotionError);
        [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                 reason:@"large-demotion-failed"];
        return;
    }
    if (plan.interactiveRecordToMount != nil) {
        self.pendingOpeningDemotedBundleIdentifier =
            plan.interactiveRecordToMount.bundleIdentifier;
    }

    if (plan.kind == MFSmallWindowSessionSelectionFocusExisting) {
        MFSmallWindowSessionRecord *record = plan.existingRecord;
        MFSmallWindowService *worker = self.workersByBundle[record.bundleIdentifier];
        MFSmallWindowCoordinator *coordinator =
            (MFSmallWindowCoordinator *)worker.context.coordinator;
        if (worker != nil && coordinator == nil &&
            record.presentation == MFSmallWindowSessionPresentationNone &&
            record.workspaceFullRetained) {
            if ([self.pendingInitialMiniBundleIdentifier
                    isEqualToString:bundleIdentifier]) {
                worker.context.pendingInitialPresentation =
                    MFSmallWindowInitialPresentationMini;
                worker.context.pendingMiniAnchorSide =
                    self.pendingInitialMiniAnchorSide;
                worker.context.pendingMiniAnchorSideValid = YES;
                self.pendingInitialMiniBundleIdentifier = nil;
            }
            record.transitionInFlight = YES;
            worker.context.transitionInFlight = YES;
            record.underlayBundleIdentifier = @"com.apple.springboard";
            worker.context.activeRequestWorkspaceSourceBundleIdentifier =
                record.underlayBundleIdentifier;
            [self stageNotificationConversationIdentifier:conversationIdentifier
                                                 forWorker:worker];
            [worker performOpenBundleIdentifier:bundleIdentifier fromSource:source];
            if (worker.context.activeReport != nil) {
                [worker recordReportEvent:
                    @"workspace-full-retained-context-selected-for-floating"
                                  details:@{
                    @"sameContextRequired": @YES,
                    @"sameSceneRequired": @YES,
                    @"homeUnderlayRequired": @YES,
                    @"callbackGenerationAtSelection":
                        @(worker.context.callbackGeneration)
                }
                                 terminal:NO];
            }
            return;
        }
        MFSmallWindowSessionPresentation originalPresentation = record.presentation;
        MFSmallWindowSessionRecord *previousFocusedRecord =
            self.sessionRegistry.focusedRecord;
        NSError *sourceContractError = nil;
        NSDictionary<NSString *, id> *sourceContract = nil;
        if (![self validateFloatingContractForWorker:worker
                expectedPresentation:originalPresentation
                     requireSettled:YES
                         diagnostics:&sourceContract
                                error:&sourceContractError]) {
            [worker recordReportEvent:@"existing-focus-source-contract-rejected"
                              details:@{
                @"error": sourceContractError.localizedDescription ?: @"",
                @"contract": sourceContract ?: @{}
            }
                             terminal:NO];
            [self requestCloseWorker:worker
                              reason:@"existing-source-contract-invalid"];
            [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                     reason:
                @"existing-source-contract-invalid"];
            return;
        }
        BOOL (^rollbackExistingPresentation)(NSError **) =
            ^BOOL(NSError **rollbackError) {
            NSError *localError = nil;
            BOOL uiRestored = YES;
            if (originalPresentation ==
                    MFSmallWindowSessionPresentationLightweight) {
                if (coordinator.state == MFSmallWindowStateEdgeHidden) {
                    uiRestored = [coordinator
                        restoreMinimizedWithError:&localError];
                }
                if (uiRestored &&
                    coordinator.state == MFSmallWindowStateMini) {
                    uiRestored = [coordinator
                        restoreLightweightWithError:&localError];
                }
            } else if (originalPresentation ==
                    MFSmallWindowSessionPresentationMini) {
                if (coordinator.state == MFSmallWindowStateEdgeHidden) {
                    uiRestored = [coordinator
                        restoreMinimizedWithError:&localError];
                } else if (coordinator.state ==
                        MFSmallWindowStateLightweight) {
                    uiRestored = [coordinator minimizeWithError:&localError];
                }
            } else if (originalPresentation ==
                    MFSmallWindowSessionPresentationEdgeHidden) {
                if (coordinator.state == MFSmallWindowStateLightweight) {
                    uiRestored = [coordinator minimizeWithError:&localError];
                }
                if (uiRestored &&
                    coordinator.state == MFSmallWindowStateMini) {
                    uiRestored = [coordinator hideAtEdgeWithError:&localError];
                }
            } else {
                uiRestored = NO;
            }
            BOOL registryRestored = uiRestored &&
                [self.sessionRegistry updateRecord:record
                                      presentation:originalPresentation
                                             error:&localError];
            if (registryRestored && previousFocusedRecord != nil &&
                previousFocusedRecord != record) {
                registryRestored = [self.sessionRegistry
                    markRecordFocused:previousFocusedRecord
                               atDate:[NSDate date]
                                error:&localError];
            }
            BOOL stable = registryRestored &&
                [self validateFloatingContractForWorker:worker
                    expectedPresentation:originalPresentation
                         requireSettled:YES
                             diagnostics:NULL
                                    error:&localError];
            if (!stable && rollbackError != NULL) {
                *rollbackError = localError;
            }
            return stable;
        };
        NSError *restoreError = nil;
        BOOL restored = worker != nil && coordinator != nil;
        if (restored && coordinator.state == MFSmallWindowStateEdgeHidden) {
            restored = [coordinator restoreMinimizedWithError:&restoreError];
        }
        if (restored && coordinator.state == MFSmallWindowStateMini) {
            restored = [coordinator restoreLightweightWithError:&restoreError];
        }
        if (!restored || coordinator.state != MFSmallWindowStateLightweight) {
            NSLog(@"[MeiFlow] small-window router stage=existing-restore-failed bundle=%@ error=%@",
                  bundleIdentifier, restoreError);
            NSError *rollbackError = nil;
            BOOL rolledBack = rollbackExistingPresentation(&rollbackError);
            if (!rolledBack) {
                [self requestCloseWorker:worker
                                  reason:@"existing-restore-contract-failed"];
            }
            [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                     reason:@"existing-restore-failed"];
            return;
        }
        NSError *focusPresentationError = nil;
        if (![worker.context.presenter bringPresentationToFrontWithError:
                &focusPresentationError]) {
            NSLog(@"[MeiFlow] small-window router stage=existing-z-order-focus-failed bundle=%@ error=%@",
                  bundleIdentifier, focusPresentationError);
            NSError *rollbackError = nil;
            if (!rollbackExistingPresentation(&rollbackError)) {
                [self requestCloseWorker:worker
                                  reason:@"existing-z-order-contract-failed"];
            }
            [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                     reason:@"existing-z-order-focus-failed"];
            return;
        }
        NSError *registryError = nil;
        BOOL registryCommitted = [self.sessionRegistry updateRecord:record
                                    presentation:
                MFSmallWindowSessionPresentationLightweight
                                           error:&registryError] &&
            [self.sessionRegistry markRecordFocused:record
                                               atDate:[NSDate date]
                                                error:&registryError];
        NSDictionary<NSString *, id> *targetContract = nil;
        NSError *targetContractError = nil;
        BOOL targetStable = registryCommitted &&
            [self validateFloatingContractForWorker:worker
                expectedPresentation:
                    MFSmallWindowSessionPresentationLightweight
                     requireSettled:YES
                         diagnostics:&targetContract
                                error:&targetContractError];
        if (!targetStable) {
            NSLog(@"[MeiFlow] small-window router stage=existing-registry-commit-failed bundle=%@ error=%@",
                  bundleIdentifier, targetContractError ?: registryError);
            NSError *rollbackError = nil;
            BOOL rolledBack = rollbackExistingPresentation(&rollbackError);
            [worker recordReportEvent:
                (rolledBack ? @"existing-focus-contract-rolled-back" :
                              @"existing-focus-contract-fail-closed")
                              details:@{
                @"targetContract": targetContract ?: @{},
                @"targetError":
                    (targetContractError ?: registryError).localizedDescription ?:
                        @"",
                @"rollbackError": rollbackError.localizedDescription ?: @""
            }
                             terminal:NO];
            if (!rolledBack) {
                [self requestCloseWorker:worker
                                  reason:@"existing-registry-contract-failed"];
            }
            [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                     reason:@"existing-registry-commit-failed"];
            return;
        }
        [worker recordReportEvent:@"session-registry-focused-existing"
                          details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"focusSequence": @(record.focusSequence),
            @"shell": [worker.context.presenter diagnosticSnapshot]
        }
                         terminal:NO];
        [self stageNotificationConversationIdentifier:conversationIdentifier
                                             forWorker:worker];
        [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                 reason:@"focused-existing"];
        return;
    }

    NSError *admissionError = nil;
    MFSmallWindowSessionRecord *record =
        [self.sessionRegistry admitBundleIdentifier:bundleIdentifier
                                             atDate:[NSDate date]
                                              error:&admissionError];
    if (record == nil) {
        NSLog(@"[MeiFlow] small-window router stage=admission-failed bundle=%@ error=%@",
              bundleIdentifier, admissionError);
        [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                 reason:@"admission-failed"];
        return;
    }
    MFSmallWindowService *worker = [[MFSmallWindowService alloc]
        initWorkerWithBundleIdentifier:bundleIdentifier router:self];
    record.sessionContext = worker.context;
    record.openTransaction = worker.context.openTransaction;
    record.transitionInFlight = YES;
    worker.context.transitionInFlight = YES;
    NSString *frontmost = MFFrontmostApplicationBundleIdentifier() ?: @"";
    record.underlayBundleIdentifier =
        [frontmost isEqualToString:bundleIdentifier] ?
            @"com.apple.springboard" : frontmost;
    worker.context.activeRequestWorkspaceSourceBundleIdentifier =
        record.underlayBundleIdentifier;
    if ([self.pendingInitialMiniBundleIdentifier
            isEqualToString:bundleIdentifier]) {
        worker.context.pendingInitialPresentation =
            MFSmallWindowInitialPresentationMini;
        worker.context.pendingMiniAnchorSide = self.pendingInitialMiniAnchorSide;
        worker.context.pendingMiniAnchorSideValid = YES;
        self.pendingInitialMiniBundleIdentifier = nil;
    }
    self.workersByBundle[bundleIdentifier] = worker;
    [self stageNotificationConversationIdentifier:conversationIdentifier
                                         forWorker:worker];
    [worker performOpenBundleIdentifier:bundleIdentifier fromSource:source];
}

- (void)finishRouterTransitionForBundleIdentifier:(NSString *)bundleIdentifier
                                           reason:(NSString *)reason {
    [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                 expectedGeneration:0
                                             reason:reason];
}

- (void)finishRouterTransitionForBundleIdentifier:(NSString *)bundleIdentifier
                                expectedGeneration:(NSUInteger)expectedGeneration
                                            reason:(NSString *)reason {
    if (!self.routerMode) {
        return;
    }
    if ((self.routerTransitionRequiresGeneration && expectedGeneration == 0) ||
        (expectedGeneration > 0 &&
         self.routerTransitionGeneration != expectedGeneration)) {
        NSLog(@"[MeiFlow] small-window router stage=stale-generation-finish-ignored bundle=%@ active=%@ expectedGeneration=%lu activeGeneration=%lu reason=%@",
              bundleIdentifier ?: @"",
              self.routerTransitionBundleIdentifier ?: @"",
              (unsigned long)expectedGeneration,
              (unsigned long)self.routerTransitionGeneration,
              reason ?: @"");
        return;
    }
    if (self.routerTransitionBundleIdentifier.length > 0 &&
        bundleIdentifier.length > 0 &&
        ![self.routerTransitionBundleIdentifier isEqualToString:bundleIdentifier]) {
        NSLog(@"[MeiFlow] small-window router stage=stale-finish-ignored bundle=%@ active=%@ reason=%@",
              bundleIdentifier, self.routerTransitionBundleIdentifier, reason ?: @"");
        return;
    }
    if (self.pendingOpeningDemotedBundleIdentifier.length > 0) {
        if ([reason isEqualToString:@"floating-owner-committed"]) {
            self.pendingOpeningDemotedBundleIdentifier = nil;
        } else {
            [self rollbackPendingOpeningDemotionWithReason:reason];
        }
    }
    if ([self.pendingInitialMiniBundleIdentifier
            isEqualToString:bundleIdentifier]) {
        self.pendingInitialMiniBundleIdentifier = nil;
    }
    NSLog(@"[MeiFlow] small-window router stage=transition-finished bundle=%@ reason=%@ registry=%@",
          bundleIdentifier ?: @"", reason ?: @"", self.sessionRegistry.diagnosticSnapshot);
    self.routerTransitionInFlight = NO;
    self.routerTransitionBundleIdentifier = nil;
    self.routerTransitionRequiresGeneration = NO;
    [self.launcherController setHiddenForActiveWindow:NO];
    [self.launcherController setInputSuppressedForTransition:NO];
    [self persistRootActiveSessionIndex];
    [self drainPendingRouterRequest];
}

- (void)rollbackPendingOpeningDemotionWithReason:(NSString *)reason {
    NSString *bundleIdentifier =
        self.pendingOpeningDemotedBundleIdentifier;
    self.pendingOpeningDemotedBundleIdentifier = nil;
    if (bundleIdentifier.length == 0) {
        return;
    }
    MFSmallWindowSessionRecord *record =
        [self.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
    MFSmallWindowService *worker = self.workersByBundle[bundleIdentifier];
    MFSmallWindowCoordinator *coordinator = worker.context.coordinator;
    if (record == nil || worker == nil ||
        coordinator.state != MFSmallWindowStateMini) {
        NSLog(@"[MeiFlow] small-window router stage=opening-demotion-rollback-skipped bundle=%@ reason=%@",
              bundleIdentifier, reason ?: @"");
        if (worker != nil) {
            [self requestCloseWorker:worker
                              reason:@"opening-demotion-rollback-source-invalid"];
        }
        return;
    }
    NSDictionary<NSString *, id> *sourceContract = nil;
    NSError *sourceContractError = nil;
    if (![self validateFloatingContractForWorker:worker
            expectedPresentation:MFSmallWindowSessionPresentationMini
                 requireSettled:YES
                     diagnostics:&sourceContract
                            error:&sourceContractError]) {
        [worker recordReportEvent:
            @"opening-demotion-rollback-source-contract-rejected"
                          details:@{
            @"reason": reason ?: @"unknown",
            @"error": sourceContractError.localizedDescription ?: @"",
            @"contract": sourceContract ?: @{}
        }
                         terminal:NO];
        [self requestCloseWorker:worker
                          reason:@"opening-demotion-rollback-source-invalid"];
        return;
    }
    NSError *restoreError = nil;
    BOOL restored = [coordinator restoreLightweightWithError:&restoreError];
    NSDictionary<NSString *, id> *targetContract = nil;
    NSError *targetError = nil;
    BOOL committed = restored && [self synchronizeRecordForWorker:worker
        presentation:MFSmallWindowSessionPresentationLightweight] &&
        [self validateFloatingContractForWorker:worker
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:&targetContract
                            error:&targetError];
    BOOL sourceRestored = NO;
    NSError *sourceRestoreError = nil;
    if (!committed) {
        BOOL presenterRestored = coordinator.state == MFSmallWindowStateMini ||
            [coordinator minimizeWithError:&sourceRestoreError];
        sourceRestored = presenterRestored &&
            [self synchronizeRecordForWorker:worker
                presentation:MFSmallWindowSessionPresentationMini] &&
            [self validateFloatingContractForWorker:worker
                expectedPresentation:MFSmallWindowSessionPresentationMini
                     requireSettled:YES
                         diagnostics:NULL
                                error:&sourceRestoreError];
        if (!sourceRestored) {
            [self requestCloseWorker:worker
                              reason:@"opening-demotion-rollback-failed"];
        }
    }
    [worker recordReportEvent:(committed ?
         @"opening-demotion-rolled-back" :
         @"opening-demotion-rollback-failed")
                      details:@{
        @"reason": reason ?: @"unknown",
        @"restoreError": restoreError.localizedDescription ?: @"",
        @"targetError": targetError.localizedDescription ?: @"",
        @"targetContract": targetContract ?: @{},
        @"registryCommittedAfterUI": @(committed),
        @"sourceMiniRestoredAfterFailure": @(sourceRestored),
        @"sourceRestoreError": sourceRestoreError.localizedDescription ?: @""
    }
                     terminal:NO];
}

- (void)drainPendingRouterRequest {
    if (self.routerTransitionInFlight) {
        return;
    }
    if ([self beginNextPendingRouterClose]) {
        return;
    }
    if (self.pendingOpenRequests.count == 0) {
        [self drainPendingLauncherIntentForReason:@"router-queue-empty"];
        return;
    }
    NSDictionary<NSString *, id> *request = self.pendingOpenRequests.firstObject;
    [self.pendingOpenRequests removeObjectAtIndex:0];
    NSString *bundleIdentifier =
        [request[@"bundleIdentifier"] isKindOfClass:NSString.class] ?
            request[@"bundleIdentifier"] : @"";
    MFSmallWindowRequestSource source =
        (MFSmallWindowRequestSource)[request[@"source"] unsignedIntegerValue];
    NSString *conversationIdentifier =
        [request[@"conversationIdentifier"] isKindOfClass:NSString.class] ?
            request[@"conversationIdentifier"] : nil;
    if ([request[@"routeKind"] isEqualToString:@"fullscreen-shrink"]) {
        [self routeFullscreenShrinkBundleIdentifier:bundleIdentifier
                                         anchorSide:
            (MFSmallWindowMiniAnchorSide)[request[@"anchorSide"] integerValue]];
        return;
    }
    [self routeOpenBundleIdentifier:bundleIdentifier
                         fromSource:source
             conversationIdentifier:conversationIdentifier];
}

- (BOOL)enqueueLatestPendingOpenRequest:
        (NSDictionary<NSString *, id> *)request {
    if (!self.routerMode || request.count == 0) {
        return NO;
    }
    NSString *bundleIdentifier =
        [request[@"bundleIdentifier"] isKindOfClass:NSString.class] ?
            request[@"bundleIdentifier"] : @"";
    NSString *routeKind =
        [request[@"routeKind"] isKindOfClass:NSString.class] ?
            request[@"routeKind"] : @"open";
    if (bundleIdentifier.length == 0) {
        return NO;
    }

    NSMutableIndexSet *replaceableIndexes = [NSMutableIndexSet indexSet];
    [self.pendingOpenRequests enumerateObjectsUsingBlock:^(
        NSDictionary<NSString *, id> *queued,
        NSUInteger index,
        __unused BOOL *stop
    ) {
        BOOL internalReplay =
            [queued[@"internalReplacementReplay"] boolValue];
        if (!internalReplay) {
            [replaceableIndexes addIndex:index];
        }
    }];
    [self.pendingOpenRequests removeObjectsAtIndexes:replaceableIndexes];

    for (NSUInteger index = 0;
            index < self.pendingOpenRequests.count; index += 1) {
        NSDictionary<NSString *, id> *queued =
            self.pendingOpenRequests[index];
        NSString *queuedBundle =
            [queued[@"bundleIdentifier"] isKindOfClass:NSString.class] ?
                queued[@"bundleIdentifier"] : @"";
        NSString *queuedRoute =
            [queued[@"routeKind"] isKindOfClass:NSString.class] ?
                queued[@"routeKind"] : @"open";
        if ([queued[@"internalReplacementReplay"] boolValue] &&
            [queuedBundle isEqualToString:bundleIdentifier] &&
            [queuedRoute isEqualToString:routeKind]) {
            NSMutableDictionary<NSString *, id> *updated =
                [request mutableCopy];
            updated[@"internalReplacementReplay"] = @YES;
            self.pendingOpenRequests[index] = [updated copy];
            NSLog(@"[MeiFlow] small-window router stage=request-coalesced bundle=%@ active=%@ latestWins=1 pending=%lu internalReplayUpdated=1",
                  bundleIdentifier,
                  self.routerTransitionBundleIdentifier ?: @"",
                  (unsigned long)self.pendingOpenRequests.count);
            return YES;
        }
    }

    [self.pendingOpenRequests addObject:[request copy]];
    NSLog(@"[MeiFlow] small-window router stage=request-coalesced bundle=%@ active=%@ latestWins=1 pending=%lu internalReplayUpdated=0",
          bundleIdentifier,
          self.routerTransitionBundleIdentifier ?: @"",
          (unsigned long)self.pendingOpenRequests.count);
    return YES;
}

- (BOOL)beginNextPendingRouterClose {
    while (self.pendingCloseRequests.count > 0) {
        NSDictionary<NSString *, NSString *> *request =
            self.pendingCloseRequests.firstObject;
        [self.pendingCloseRequests removeObjectAtIndex:0];
        NSString *bundleIdentifier = request[@"bundleIdentifier"] ?: @"";
        MFSmallWindowService *worker = self.workersByBundle[bundleIdentifier];
        MFSmallWindowSessionRecord *record =
            [self.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
        if (worker == nil || record == nil || record.sessionContext != worker.context) {
            continue;
        }
        self.routerTransitionInFlight = YES;
        self.routerTransitionBundleIdentifier = bundleIdentifier;
        self.routerTransitionGeneration += 1;
        self.routerTransitionRequiresGeneration = NO;
        record.transitionInFlight = YES;
        worker.context.transitionInFlight = YES;
        [self reconcileKeyboardExternalizationStateForReason:
            @"router-close-transition-started"];
        [self.launcherController setInputSuppressedForTransition:YES];
        [worker closeActiveWindowWithReason:request[@"reason"] ?: @"external-request"];
        return YES;
    }
    return NO;
}

- (void)requestCloseWorker:(MFSmallWindowService *)worker
                     reason:(NSString *)reason {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self requestCloseWorker:worker reason:reason];
        });
        return;
    }
    if (!self.routerMode || worker == nil || worker.context == nil) {
        return;
    }
    NSString *bundleIdentifier = worker.context.bundleIdentifier;
    MFSmallWindowSessionRecord *record =
        [self.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
    if (bundleIdentifier.length == 0 || record == nil ||
        record.sessionContext != worker.context ||
        self.workersByBundle[bundleIdentifier] != worker) {
        return;
    }
    if (self.routerTransitionInFlight) {
        BOOL alreadyQueued = NO;
        for (NSDictionary<NSString *, NSString *> *pending in
                self.pendingCloseRequests) {
            if ([pending[@"bundleIdentifier"] isEqualToString:
                    bundleIdentifier]) {
                alreadyQueued = YES;
                break;
            }
        }
        if (!alreadyQueued) {
            [self.pendingCloseRequests addObject:@{
                @"bundleIdentifier": bundleIdentifier,
                @"reason": reason ?: @"external-request"
            }];
        }
        return;
    }
    self.routerTransitionInFlight = YES;
    self.routerTransitionBundleIdentifier = bundleIdentifier;
    self.routerTransitionGeneration += 1;
    self.routerTransitionRequiresGeneration = NO;
    record.transitionInFlight = YES;
    worker.context.transitionInFlight = YES;
    [self reconcileKeyboardExternalizationStateForReason:
        @"worker-close-transition-started"];
    [self.launcherController setInputSuppressedForTransition:YES];
    [worker closeActiveWindowWithReason:reason ?: @"external-request"];
}
