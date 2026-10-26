- (void)openBundleIdentifier:(NSString *)bundleIdentifier
                  fromSource:(MFSmallWindowRequestSource)source {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self openBundleIdentifier:bundleIdentifier fromSource:source];
        });
        return;
    }
    if (self.routerMode) {
        if (bundleIdentifier.length == 0) return;
        self.routingComponent.pendingRoleRequest = nil;
        [self supersedePendingOpenContinuationsWithReason:@"newer-user-open"];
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
    return [self openNotificationBundleIdentifierIfAdmissible:bundleIdentifier
                                     conversationIdentifier:conversationIdentifier
                                                       goal:conversationIdentifier.length > 0 ?
            MFSmallWindowRequestGoalConversationWindow : MFSmallWindowRequestGoalAppWindow
                                             outcomeHandler:nil];
}

- (BOOL)openNotificationBundleIdentifierIfAdmissible:
        (NSString *)bundleIdentifier
                             conversationIdentifier:
        (NSString *)conversationIdentifier
                                               goal:(MFSmallWindowRequestGoal)goal
                                     outcomeHandler:
        (void (^)(NSDictionary<NSString *, id> *snapshot))outcomeHandler {
    return [self admitApplicationBundleIdentifier:bundleIdentifier
        conversationIdentifier:conversationIdentifier goal:goal
        source:MFSmallWindowRequestSourceNotificationAction outcomeHandler:outcomeHandler];
}

- (BOOL)openBarrageBundleIdentifierIfAdmissible:
        (NSString *)bundleIdentifier
                    conversationIdentifier:
        (NSString *)conversationIdentifier
                                      goal:(MFSmallWindowRequestGoal)goal
                            outcomeHandler:
        (void (^)(NSDictionary<NSString *, id> *snapshot))outcomeHandler {
    return [self admitApplicationBundleIdentifier:bundleIdentifier
        conversationIdentifier:conversationIdentifier goal:goal
        source:MFSmallWindowRequestSourceBarrage outcomeHandler:outcomeHandler];
}

- (BOOL)admitApplicationBundleIdentifier:(NSString *)bundleIdentifier
                  conversationIdentifier:(NSString *)conversationIdentifier
                                    goal:(MFSmallWindowRequestGoal)goal
                                  source:(MFSmallWindowRequestSource)source
                          outcomeHandler:(void (^)(NSDictionary *snapshot))outcomeHandler {
    if (![NSThread isMainThread] ||
        goal > MFSmallWindowRequestGoalConversationWindow) {
        return NO;
    }
    typeof(self) root = self.routerMode ? self : (typeof(self))self.router;
    NSString *normalized = [bundleIdentifier
        stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (root == nil || !root.routingComponent.started || normalized.length == 0 ||
        normalized.length > 255 ||
        ![normalized isEqualToString:bundleIdentifier] ||
        !MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES) ||
        MFSmallWindowInstalledApplicationForBundleIdentifier(normalized) == nil) {
        return NO;
    }
    BOOL exactConversationRequest = conversationIdentifier.length > 0 &&
        MFSmallWindowConversationHandleExists(normalized,
                                               conversationIdentifier);
    NSString *admittedConversationIdentifier = exactConversationRequest &&
        goal == MFSmallWindowRequestGoalConversationWindow ?
        conversationIdentifier : nil;

    if (root.routingComponent.transitionInFlight || root.routingComponent.pendingOpenRequests.count > 0 ||
        [root hasPendingSceneDestructionCleanup]) {
        // Historical entry source cannot identify current intent: a Mini tap
        // from a notification-created window is still a protected user goal.
        for (NSDictionary<NSString *, id> *request in root.routingComponent.pendingOpenRequests) {
            if (source != MFSmallWindowRequestSourceExternalApplication &&
                [request[@"notificationRequestIdentifier"] length] == 0) {
                return NO;
            }
        }
    } else {
        MFSmallWindowSessionSelectionPlan *plan =
            [root.routingComponent.sessionRegistry selectionPlanForBundleIdentifier:normalized
                                                            atDate:[NSDate date]];
        if (plan.kind == MFSmallWindowSessionSelectionRejected) {
            NSLog(@"[MeiFlow] notification-small-window stage=preflight-rejected section=%@ reason=%@",
                  normalized,
                  plan.rejectionReason ?: @"");
            return NO;
        }
    }
    root.routingComponent.pendingRoleRequest = nil;
    [root supersedePendingOpenContinuationsWithReason:@"newer-notification-request"];
    MFSmallWindowRequestOutcome *outcome =
        [[MFSmallWindowRequestOutcome alloc] initWithRequestIdentifier:NSUUID.UUID.UUIDString
            bundleIdentifier:normalized goal:goal source:source];
    root.routingComponent.activeNotificationOutcome = outcome;
    root.routingComponent.notificationOutcomeHandler = outcomeHandler;
    [root publishNotificationRequestOutcome:outcome];
    [root routeOpenBundleIdentifier:normalized
                         fromSource:source
             conversationIdentifier:admittedConversationIdentifier
      notificationRequestIdentifier:outcome.requestIdentifier];
    return YES;
}

// An issued close is mandatory cleanup; opening its old replacement target is
// only an optional continuation. New user intent cancels the latter in every
// queue, without releasing the active owner transaction or its close requests.
- (void)supersedePendingOpenContinuationsWithReason:(NSString *)reason {
    for (MFSmallWindowService *worker in self.routingComponent.serviceFacadeWorkersSnapshot) {
        [worker.context.presenter clearNotificationFailureMessage];
    }
    self.routingComponent.pendingLauncherIntentGeneration += 1;
    self.routingComponent.pendingLauncherIntent = nil;
    self.routingComponent.pendingInitialMiniBundleIdentifier = nil;
    [self.routingComponent.pendingOpenRequests removeAllObjects];
    [self finishNotificationRequestWithIdentifier:
        self.routingComponent.activeNotificationOutcome.requestIdentifier
        reason:reason superseded:YES];
}

- (NSString *)launcherIntentDeferralReason {
    NSAssert(NSThread.isMainThread,
             @"Launcher intent state must be read on the main thread.");
    typeof(self) root = self.routerMode ? self : (typeof(self))self.router;
    if (root == nil) {
        return @"router-unavailable";
    }
    if (root.routingComponent.transitionInFlight) {
        return @"router-transition";
    }
    if ([root hasPendingSceneDestructionCleanup]) return @"scene-destruction-cleanup";
    if (root.routingComponent.lockStateRecoveryInFlight) {
        return @"lock-recovery-in-flight";
    }
    if (root.routingComponent.lockStateRecoveryWitnessArmed) {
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
    typeof(self) root = self.routerMode ? self : (typeof(self))self.router;
    if (root == nil || bundleIdentifier.length == 0) {
        return;
    }
    root.routingComponent.pendingRoleRequest = nil;
    [root supersedePendingOpenContinuationsWithReason:@"newer-launcher-intent"];
    root.routingComponent.pendingLauncherIntent = @{
        @"bundleIdentifier": bundleIdentifier,
        @"source": @(source),
        @"anchorSide": @(side),
        @"anchorSideValid": @(anchorSideValid),
        @"capturedAt": [NSDate date],
        @"intentGeneration": @(root.routingComponent.pendingLauncherIntentGeneration)
    };
    // Store the replacement first: cancellation may finish old rollback
    // cleanup and schedule a router drain synchronously.
    for (MFSmallWindowService *worker in
            root.routingComponent.serviceFacadeWorkersSnapshot) {
        [worker.context cancelPendingWorkspaceRestorationWithReason:
            @"superseded-by-launcher-intent"];
    }
    NSLog(@"[MeiFlow] small-window launcher-intent event=captured generation=%lu bundle=%@ source=%@ anchorSide=%@ anchorSideValid=%d reason=%@ latestWins=1 sceneMutation=0",
          (unsigned long)root.routingComponent.pendingLauncherIntentGeneration,
          bundleIdentifier,
          MFSmallWindowRequestSourceName(source),
          side == MFSmallWindowMiniAnchorSideLeft ? @"left" : @"right",
          anchorSideValid,
          reason ?: @"");
}

- (void)drainPendingLauncherIntentForReason:(NSString *)reason {
    NSAssert(NSThread.isMainThread,
             @"Launcher intent drain must run on the main thread.");
    typeof(self) root = self.routerMode ? self : (typeof(self))self.router;
    if (root == nil) {
        return;
    }
    root.routingComponent.pendingLauncherIntentDrainScheduled = NO;
    NSDictionary<NSString *, id> *intent = root.routingComponent.pendingLauncherIntent;
    if (intent == nil) {
        if (root.routingComponent.pendingRoleRequest != nil || root.routingComponent.pendingOpenRequests.count > 0) {
            [root drainPendingRouterRequest];
        }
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
        root.routingComponent.pendingLauncherIntent = nil;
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
        root.routingComponent.switcherVisualOcclusionActive || overlayBlocksLauncher;
    if (transientBlocked) {
        NSLog(@"[MeiFlow] small-window launcher-intent event=deferred-transient generation=%@ bundle=%@ source=%@ trigger=%@ lockState=%@ lockRoute=%@ switcherOccluded=%d overlayBlocksLauncher=%d overlayRoute=%@ ageMs=%.0f latestWins=1 sceneMutation=0",
              intent[@"intentGeneration"] ?: @0,
              bundleIdentifier,
              MFSmallWindowRequestSourceName(source),
              reason ?: @"",
              MFSystemLockStateResolutionName(lockState),
              lockRoute ?: @"",
              root.routingComponent.switcherVisualOcclusionActive,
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
    root.routingComponent.pendingLauncherIntent = nil;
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
    typeof(self) root = self.routerMode ? self : (typeof(self))self.router;
    if (root == nil || root.routingComponent.pendingLauncherIntent == nil ||
        root.routingComponent.pendingLauncherIntentDrainScheduled) {
        return;
    }
    root.routingComponent.pendingLauncherIntentDrainScheduled = YES;
    NSUInteger generation = root.routingComponent.pendingLauncherIntentGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFLauncherIntentRecheckInterval * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        root.routingComponent.pendingLauncherIntentDrainScheduled = NO;
        if (root.routingComponent.pendingLauncherIntent == nil ||
            root.routingComponent.pendingLauncherIntentGeneration != generation) {
            if (root.routingComponent.pendingLauncherIntent != nil) {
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
    typeof(self) root = self.routerMode ? self : (typeof(self))self.router;
    if (root == nil || bundleIdentifier.length == 0) {
        return;
    }
    if (attempt == 0) {
        root.routingComponent.pendingRoleRequest = nil;
        [root supersedePendingOpenContinuationsWithReason:@"newer-launcher-selection"];
    }
    NSString *deferralReason = [root launcherIntentDeferralReason];
    if (deferralReason.length > 0) {
        [root capturePendingLauncherIntentForBundleIdentifier:bundleIdentifier
                                                   fromSource:source
                                               miniAnchorSide:side
                                              anchorSideValid:anchorSideValid
                                                       reason:deferralReason];
        MFSmallWindowService *transitionWorker =
            [root.routingComponent serviceFacadeForBundleIdentifier:root.routingComponent.transitionBundleIdentifier ?: @""];
        if (transitionWorker.routingComponent.keepAliveCloseInFlight) {
            transitionWorker.routingComponent.keepAliveCloseSupersededByLauncher = YES;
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
        [root.routingComponent.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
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
            NSUInteger intentGeneration = root.routingComponent.pendingLauncherIntentGeneration;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                         (int64_t)(0.04 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                if (root.routingComponent.pendingLauncherIntentGeneration != intentGeneration) return;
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
    typeof(self) root = self.routerMode ? self : (typeof(self))self.router;
    if (bundleIdentifier.length == 0) return;
    root.routingComponent.pendingRoleRequest = nil;
    [root supersedePendingOpenContinuationsWithReason:@"newer-fullscreen-shrink"];
    [root routeFullscreenShrinkBundleIdentifier:bundleIdentifier
                                     anchorSide:side];
}

- (NSDictionary<NSString *, id> *)fullscreenShrinkPendingRequestForBundleIdentifier:
        (NSString *)bundleIdentifier anchorSide:(MFSmallWindowMiniAnchorSide)side {
    NSMutableDictionary *request = [@{
        @"bundleIdentifier": bundleIdentifier,
        @"source": @(MFSmallWindowRequestSourceFullscreenShrink),
        @"anchorSide": @(side)
    } mutableCopy];
    if ([self.routingComponent.interactiveShrink.bundleIdentifier isEqualToString:bundleIdentifier]) {
        // Finger release clears the Root's live gesture reference. The
        // queued request must retain its own progress and terminal state.
        request[@"interactiveShrink"] = self.routingComponent.interactiveShrink;
    }
    return [request copy];
}

- (void)routeFullscreenShrinkBundleIdentifier:(NSString *)bundleIdentifier
                                   anchorSide:(MFSmallWindowMiniAnchorSide)side {
    if (!self.routerMode || bundleIdentifier.length == 0) {
        return;
    }
    if (!MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES)) return;
    // A keyboard that is up stays bound to the fullscreen presentation's layer
    // host: after the hand-over nothing shows it while the App still believes
    // it is up (device, 394). Collapse it first, as the small-window drag does;
    // a later focus shows it again under the new presenter.
    [MFKeyboardStateBridge requestDismissalForBundleIdentifier:bundleIdentifier
                                               sceneIdentifier:nil
                                                        reason:@"fullscreen-shrink"];
    NSString *shrinkDeferralReason = [self floatingIntentDeferralReason];
    if (shrinkDeferralReason.length > 0) {
        // The live hand-over cannot happen now; the queued request opens the
        // ordinary way. The takeover must not keep SpringBoard's gesture
        // (nor a Home continuation) waiting for it.
        [[MFFullscreenShrinkTakeover sharedTakeover] cancelForBundleIdentifier:bundleIdentifier
            reason:[@"shrink-deferred:" stringByAppendingString:shrinkDeferralReason]];
        [self enqueueLatestPendingOpenRequest:
            [self fullscreenShrinkPendingRequestForBundleIdentifier:bundleIdentifier anchorSide:side]];
        return;
    }

    NSString *frontmostBundleIdentifier = nil;
    MFFrontmostApplicationResolutionState frontmostState =
        MFResolveFrontmostApplication(&frontmostBundleIdentifier, NULL);
    if (frontmostState != MFFrontmostApplicationResolutionStateApplication ||
        ![frontmostBundleIdentifier isEqualToString:bundleIdentifier]) {
        // A delayed shrink is not permission to reopen an App the user has left.
        NSLog(@"[MeiFlow] small-window router stage=fullscreen-shrink-source-no-longer-current bundle=%@ frontmostState=%lu sceneMutation=0",
              bundleIdentifier, (unsigned long)frontmostState);
        [[MFFullscreenShrinkTakeover sharedTakeover] cancelForBundleIdentifier:bundleIdentifier
                                                                         reason:@"shrink-source-no-longer-current"];
        return;
    }

    // The user's target is Mini regardless of occupied Lightweight/Edge roles.
    // The explicit Mini selection plan retires only an older Mini if needed.
    self.routingComponent.pendingInitialMiniBundleIdentifier = bundleIdentifier;
    self.routingComponent.pendingInitialMiniAnchorSide = side;

    [self routeOpenBundleIdentifier:bundleIdentifier
                         fromSource:MFSmallWindowRequestSourceFullscreenShrink];
}

- (BOOL)demoteRecordToMini:(MFSmallWindowSessionRecord *)record
                      error:(NSError **)error {
    if (record == nil) {
        return YES;
    }
    MFSmallWindowService *worker = [self.routingComponent serviceFacadeForBundleIdentifier:record.bundleIdentifier];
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
        [self.routingComponent serviceFacadeForBundleIdentifier:interactiveRecord.bundleIdentifier];
    MFSmallWindowService *mountedWorker =
        [self.routingComponent serviceFacadeForBundleIdentifier:mountedRecord.bundleIdentifier];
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
        mountedCoordinator.state != MFSmallWindowStateMini ||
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
            expectedPresentation:MFSmallWindowSessionPresentationMini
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
    MFSmallWindowShellPresenter *interactiveInputPresenter = interactiveWorker.context.presenter;
    MFSmallWindowShellPresenter *mountedInputPresenter = mountedWorker.context.presenter;
    __block BOOL inputBatchActive = NO;
    void (^beginInputBatch)(void) = ^{
        if (inputBatchActive) return;
        inputBatchActive = YES;
        [interactiveInputPresenter beginRoleInputTransition];
        [mountedInputPresenter beginRoleInputTransition];
    };
    void (^endInputBatch)(void) = ^{
        if (!inputBatchActive) return;
        inputBatchActive = NO;
        // Both participants already have their final model roles here. Their
        // pose animation callbacks can no longer publish the old Mini role.
        [interactiveInputPresenter endRoleInputTransition];
        [mountedInputPresenter endRoleInputTransition];
    };
    BOOL (^restoreSourcePresentations)(NSError **) =
        ^BOOL(NSError **rollbackError) {
        NSError *localError = nil;
        BOOL interactiveRestored = YES;
        if (interactiveRestored &&
            interactiveCoordinator.state == MFSmallWindowStateMini) {
            interactiveRestored = [interactiveCoordinator
                restoreLightweightWithError:&localError];
        }
        interactiveRestored = interactiveRestored &&
            interactiveCoordinator.state == MFSmallWindowStateLightweight;

        BOOL mountedRestored = YES;
        if (mountedCoordinator.state == MFSmallWindowStateLightweight) {
            [mountedWorker.context.presenter
                setNextMiniEntryRestoresExistingCenter];
            mountedRestored = [mountedCoordinator minimizeWithError:&localError];
            if (!mountedRestored) {
                [mountedWorker.context.presenter
                    clearPendingMiniAnchorOverride];
            }
        }
        mountedRestored = mountedRestored &&
            mountedCoordinator.state == MFSmallWindowStateMini;

        endInputBatch();
        BOOL stable = interactiveRestored && mountedRestored &&
            [self validateFloatingContractForWorker:interactiveWorker
                expectedPresentation:
                    MFSmallWindowSessionPresentationLightweight
                     requireSettled:YES
                         diagnostics:NULL
                                error:&localError] &&
            [self validateFloatingContractForWorker:mountedWorker
                expectedPresentation:MFSmallWindowSessionPresentationMini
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
    @try {
    beginInputBatch();
    NSError *transitionError = nil;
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
    BOOL committed = [self.routingComponent.sessionRegistry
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
    endInputBatch();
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

    beginInputBatch();
    NSError *mountedRollbackError = nil;
    NSError *interactiveRollbackError = nil;
    [mountedWorker.context.presenter
        setNextMiniEntryRestoresExistingCenter];
    BOOL mountedUIRolledBack = [mountedCoordinator
        minimizeWithError:&mountedRollbackError];
    if (!mountedUIRolledBack) {
        [mountedWorker.context.presenter clearPendingMiniAnchorOverride];
    }
    BOOL interactiveUIRolledBack = [interactiveCoordinator
        restoreLightweightWithError:&interactiveRollbackError];
    NSError *registryRollbackError = nil;
    BOOL registryRolledBack = mountedUIRolledBack &&
        interactiveUIRolledBack &&
        [self.routingComponent.sessionRegistry exchangeInteractiveRecord:mountedRecord
                                       withMountedRecord:interactiveRecord
                                            focusedAtDate:[NSDate date]
                                                    error:&registryRollbackError];
    endInputBatch();
    BOOL stableRollback = registryRolledBack &&
        [self validateFloatingContractForWorker:interactiveWorker
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:NULL
                            error:&registryRollbackError] &&
        [self validateFloatingContractForWorker:mountedWorker
            expectedPresentation:MFSmallWindowSessionPresentationMini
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
    } @finally {
        endInputBatch();
    }

}

- (void)stageNotificationConversationIdentifier:
        (NSString *)conversationIdentifier
                                         forWorker:
        (MFSmallWindowService *)worker {
    if (!self.routerMode || worker == nil ||
        worker.context.notificationRequestIdentifier.length == 0) {
        return;
    }
    MFSmallWindowSessionContext *context = worker.context;
    context.pendingNotificationConversationIdentifier =
        MFSmallWindowConversationHandleExists(context.bundleIdentifier,
                                              conversationIdentifier) ?
            conversationIdentifier : nil;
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
        [self commitNotificationRequestForWorker:worker];
        if (context.pendingNotificationConversationIdentifier.length == 0) {
            return;
        }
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
    NSString *notificationRequestIdentifier =
        context.notificationRequestIdentifier;
    NSString *bundleIdentifier = context.bundleIdentifier;
    MFSmallWindowSessionRecord *record =
        [self.routingComponent.sessionRegistry recordForBundleIdentifier:
            bundleIdentifier];
    NSError *contractError = nil;
    BOOL sameIntent = self.routerMode && worker != nil &&
        [self.routingComponent serviceFacadeForBundleIdentifier:bundleIdentifier] == worker &&
        record.sessionContext == context &&
        context.notificationConversationActivationGeneration == generation &&
        [context.pendingNotificationConversationIdentifier
            isEqualToString:opaqueHandle];
    if (sameIntent && !MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES)) {
        [self finishNotificationRequestWithIdentifier:notificationRequestIdentifier
            reason:@"rejected-disabled" superseded:NO];
        return;
    }
    // Every conversation platform names the notification's conversation by a
    // one-time challenge (Douyin too since 425); no other bundle stages one.
    if (sameIntent &&
        ![MFPlatformQuickReplyTransport notificationIdentityChallengeCanBeEnqueued:opaqueHandle
            bundleIdentifier:bundleIdentifier]) {
        context.pendingNotificationConversationIdentifier = nil;
        [self finishNotificationConversationForWorker:worker
            requestIdentifier:notificationRequestIdentifier
            success:NO reason:@"conversation-identity-expired"];
        return;
    }
    BOOL stableLightweight = sameIntent &&
        context.coordinator.state == MFSmallWindowStateLightweight &&
        !context.isTransitionInFlight && !record.isTransitionInFlight &&
        [self validateFloatingContractForWorker:worker
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:NULL
                            error:&contractError];
    BOOL temporarilyBlocked = sameIntent &&
        ([self floatingEnvironmentDeferralReason].length > 0 ||
         (!stableLightweight && [self floatingIntentDeferralReason].length > 0));
    if (temporarilyBlocked) {
        // Environment changes can precede the visual freeze. Keep the original
        // budget, but don't delay a valid commit just because its own router
        // transaction has not unwound yet.
        if (attempt >= MFSmallWindowNotificationConversationActivationMaximumAttempts) {
            context.pendingNotificationConversationIdentifier = nil;
            [self finishNotificationConversationForWorker:worker
                requestIdentifier:notificationRequestIdentifier
                success:NO reason:@"conversation-environment-timeout"];
        } else {
            [self scheduleNotificationConversationRetryForWorker:worker
                opaqueHandle:opaqueHandle generation:generation attempt:attempt];
        }
        return;
    }
    if (!stableLightweight) {
        if (sameIntent) {
            context.pendingNotificationConversationIdentifier = nil;
            [self finishNotificationRequestWithIdentifier:
                notificationRequestIdentifier
                reason:@"conversation-owner-contract-changed" superseded:NO];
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
    BOOL rebindComplete = [snapshot[@"rebindComplete"] boolValue];
    BOOL generationReady =
        [snapshot[@"processGeneration"] isKindOfClass:NSString.class] &&
        [snapshot[@"processGeneration"] length] == 36;
    BOOL revisionReady =
        [snapshot[@"revision"] unsignedLongLongValue] > 0;
    BOOL handlePresent = [MFPlatformQuickReplyTransport
        notificationIdentityChallengeExists:opaqueHandle
        bundleIdentifier:bundleIdentifier];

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
                    callbackWorker.context == callbackContext &&
                    [self.routingComponent serviceFacadeForBundleIdentifier:bundleIdentifier] == callbackWorker &&
                    [callbackContext.notificationRequestIdentifier
                        isEqualToString:notificationRequestIdentifier] &&
                    callbackContext.notificationConversationActivationGeneration ==
                        generation &&
                    [callbackContext.pendingNotificationConversationIdentifier
                        isEqualToString:opaqueHandle];
                if (current) {
                    callbackContext.notificationActivationTransportRequestIdentifier = nil;
                    callbackContext.pendingNotificationConversationIdentifier = nil;
                    [self finishNotificationConversationForWorker:callbackWorker
                        requestIdentifier:notificationRequestIdentifier
                        success:acknowledged && success
                        reason:reasonCode.length > 0 ? reasonCode :
                            @"conversation-activation-not-acknowledged"];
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
        NSString *requestIdentifier = [MFPlatformQuickReplyTransport
            enqueueNotificationActivationForBundleIdentifier:
                bundleIdentifier
            challengeIdentifier:opaqueHandle
            timeToLive:
                MFSmallWindowNotificationConversationActivationTimeToLive
            completion:completion];
        if (requestIdentifier.length > 0) {
            BOOL stillCurrent = worker.context == context &&
                context.notificationConversationActivationGeneration == generation &&
                [context.notificationRequestIdentifier
                    isEqualToString:notificationRequestIdentifier] &&
                [context.pendingNotificationConversationIdentifier
                    isEqualToString:opaqueHandle];
            if (stillCurrent) {
                context.notificationActivationTransportRequestIdentifier =
                    requestIdentifier;
            } else {
                // A synchronous completion/supersession may have consumed
                // this exact command before enqueue returned its identifier.
                [MFPlatformQuickReplyTransport
                    cancelPendingRequestForBundleIdentifier:bundleIdentifier
                    requestIdentifier:requestIdentifier];
            }
            NSLog(@"[MeiFlow] notification-conversation event=activation-enqueued bundle=%@ generation=%lu attempt=%lu rebindComplete=1 generationReady=1 revisionReady=1 targetPresent=1 lookupChallenge=1 selected=0 identityLogged=0 recordIDLogged=0 opaqueHandleLogged=0 tokenLogged=0 systemActionExecuted=0 exactConversationRouted=0",
                  bundleIdentifier,
                  (unsigned long)generation,
                  (unsigned long)attempt);
            return;
        }
    }

    if (attempt >=
            MFSmallWindowNotificationConversationActivationMaximumAttempts) {
        context.pendingNotificationConversationIdentifier = nil;
        [self finishNotificationConversationForWorker:worker
            requestIdentifier:notificationRequestIdentifier
            success:NO reason:@"conversation-activation-timeout"];
        NSLog(@"[MeiFlow] notification-conversation event=activation-timeout bundle=%@ generation=%lu attempts=%lu rebindComplete=%d generationReady=%d revisionReady=%d targetPresent=%d lookupChallenge=1 selected=0 identityLogged=0 recordIDLogged=0 opaqueHandleLogged=0 tokenLogged=0 systemActionExecuted=0 exactConversationRouted=0",
              bundleIdentifier,
              (unsigned long)generation,
              (unsigned long)(attempt + 1),
              rebindComplete,
              generationReady,
              revisionReady,
              handlePresent);
        return;
    }
    if (attempt == 0) {
        NSLog(@"[MeiFlow] notification-conversation event=activation-waiting bundle=%@ generation=%lu rebindComplete=%d generationReady=%d revisionReady=%d targetPresent=%d lookupChallenge=1 selected=0 maxWaitMs=%ld identityLogged=0 recordIDLogged=0 opaqueHandleLogged=0 tokenLogged=0 systemActionExecuted=0 exactConversationRouted=0",
              bundleIdentifier,
              (unsigned long)generation,
              rebindComplete,
              generationReady,
              revisionReady,
              handlePresent,
              (long)llround(
                MFSmallWindowNotificationConversationActivationRetryInterval *
                MFSmallWindowNotificationConversationActivationMaximumAttempts *
                1000.0));
    }
    [self scheduleNotificationConversationRetryForWorker:worker
        opaqueHandle:opaqueHandle generation:generation attempt:attempt];
}

- (void)scheduleNotificationConversationRetryForWorker:(MFSmallWindowService *)worker
                                           opaqueHandle:(NSString *)opaqueHandle
                                             generation:(NSUInteger)generation
                                                attempt:(NSUInteger)attempt {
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
    [self routeOpenBundleIdentifier:bundleIdentifier fromSource:source
            conversationIdentifier:conversationIdentifier
     notificationRequestIdentifier:nil];
}

- (void)routeOpenBundleIdentifier:(NSString *)bundleIdentifier
                        fromSource:(MFSmallWindowRequestSource)source
            conversationIdentifier:(NSString *)conversationIdentifier
     notificationRequestIdentifier:(NSString *)requestIdentifier {
    requestIdentifier = MFSmallWindowOptionalRequestIdentifier(requestIdentifier);
    [self routeOpenBundleIdentifier:bundleIdentifier fromSource:source
            conversationIdentifier:conversationIdentifier
     notificationRequestIdentifier:requestIdentifier
        operationRequestIdentifier:MFSmallWindowOperationRequestIdentifier(requestIdentifier)];
}

- (void)routeOpenBundleIdentifier:(NSString *)bundleIdentifier
                        fromSource:(MFSmallWindowRequestSource)source
            conversationIdentifier:(NSString *)conversationIdentifier
     notificationRequestIdentifier:(NSString *)requestIdentifier
        operationRequestIdentifier:(NSString *)operationIdentifier {
    requestIdentifier = MFSmallWindowOptionalRequestIdentifier(requestIdentifier);
    // Validate/assign the operation before retiring any existing Mini. Do not
    // regenerate it when that retirement causes an internal queue replay.
    operationIdentifier = MFSmallWindowOperationRequestIdentifier(
        MFSmallWindowOptionalRequestIdentifier(operationIdentifier) ?: requestIdentifier);
    if (bundleIdentifier.length == 0) {
        return;
    }
    if (!MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES)) {
        [self finishNotificationRequestWithIdentifier:requestIdentifier
            reason:@"rejected-disabled" superseded:NO];
        return;
    }
    if (requestIdentifier.length > 0 &&
        ![self.routingComponent.activeNotificationOutcome.requestIdentifier
            isEqualToString:requestIdentifier]) {
        if (!self.routingComponent.transitionInFlight) {
            [self drainPendingRouterRequest];
        }
        return;
    }
    // Source describes historical entry provenance. Only an exact request ID
    // grants a notification continuation; a Mini tap is a new user intent.
    if (requestIdentifier.length == 0) {
        [self finishNotificationRequestWithIdentifier:
            self.routingComponent.activeNotificationOutcome.requestIdentifier
            reason:@"newer-open-request" superseded:YES];
    }
    if ([self floatingIntentDeferralReason].length > 0) {
        NSMutableDictionary *request = [@{
            @"bundleIdentifier": bundleIdentifier,
            @"source": @(source),
            @"notificationRequestIdentifier": requestIdentifier ?: @"",
            @"operationRequestIdentifier": operationIdentifier,
            @"conversationIdentifier": conversationIdentifier ?: @""
        } mutableCopy];
        if ([self.routingComponent.pendingInitialMiniBundleIdentifier isEqualToString:bundleIdentifier]) {
            [request addEntriesFromDictionary:[self fullscreenShrinkPendingRequestForBundleIdentifier:
                bundleIdentifier anchorSide:(MFSmallWindowMiniAnchorSide)self.routingComponent.pendingInitialMiniAnchorSide]];
        }
        [self enqueueLatestPendingOpenRequest:request];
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
        [self.routingComponent.pendingInitialMiniBundleIdentifier isEqualToString:bundleIdentifier]
            ? [self.routingComponent.sessionRegistry miniSelectionPlanForBundleIdentifier:bundleIdentifier atDate:[NSDate date]]
            : [self.routingComponent.sessionRegistry selectionPlanForBundleIdentifier:bundleIdentifier atDate:[NSDate date]];
    if (plan.kind == MFSmallWindowSessionSelectionRejected) {
        NSError *invariantError = nil;
        [self.routingComponent.sessionRegistry validateInvariantsWithError:&invariantError];
        NSLog(@"[MeiFlow] small-window router stage=request-rejected bundle=%@ reason=%@ invariant=%@",
              bundleIdentifier, plan.rejectionReason, invariantError.localizedDescription ?: @"");
        [[MFFullscreenShrinkTakeover sharedTakeover] cancelForBundleIdentifier:bundleIdentifier
            reason:[@"request-rejected:" stringByAppendingString:plan.rejectionReason ?: @""]];
        [self rollbackPendingOpeningDemotionWithReason:
            @"selection-plan-rejected"];
        [self finishNotificationRequestWithIdentifier:requestIdentifier
            reason:@"selection-plan-rejected" superseded:NO];
        if ([self.routingComponent.pendingInitialMiniBundleIdentifier
                isEqualToString:bundleIdentifier]) {
            self.routingComponent.pendingInitialMiniBundleIdentifier = nil;
        }
        return;
    }

    self.routingComponent.transitionInFlight = YES;
    self.routingComponent.transitionBundleIdentifier = bundleIdentifier;
    self.routingComponent.routerTransitionNotificationRequestIdentifier = requestIdentifier;
    self.routingComponent.transitionGeneration += 1;
    self.routingComponent.transitionRequiresGeneration = NO;
    [self reconcileKeyboardExternalizationStateForReason:
        @"router-open-transition-started"];
    [self.routingComponent.launcherController setInputSuppressedForTransition:YES];

    MFSmallWindowSessionRecord *replacementRecord = plan.miniRecordToReplace ?: plan.interactiveRecordToReplace;
    if (replacementRecord != nil) {
        MFSmallWindowService *victim =
            [self.routingComponent serviceFacadeForBundleIdentifier:replacementRecord.bundleIdentifier];
        if (victim == nil || victim.context.isTransitionInFlight) {
            [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                     reason:@"replacement-worker-invalid"];
            return;
        }
        self.routingComponent.pendingInteractiveReplacementBundleIdentifier =
            replacementRecord.bundleIdentifier;
        NSMutableDictionary *replacementRequest = [@{
            @"bundleIdentifier": bundleIdentifier,
            @"source": @(source),
            @"conversationIdentifier": conversationIdentifier ?: @"",
            @"notificationRequestIdentifier": requestIdentifier ?: @"",
            @"operationRequestIdentifier": operationIdentifier,
            @"internalReplacementReplay": @YES
        } mutableCopy];
        if ([self.routingComponent.pendingInitialMiniBundleIdentifier isEqualToString:bundleIdentifier]) {
            [replacementRequest addEntriesFromDictionary:[self fullscreenShrinkPendingRequestForBundleIdentifier:
                bundleIdentifier anchorSide:(MFSmallWindowMiniAnchorSide)self.routingComponent.pendingInitialMiniAnchorSide]];
        }
        [self.routingComponent.pendingOpenRequests insertObject:replacementRequest atIndex:0];
        victim.context.transitionInFlight = YES;
        replacementRecord.transitionInFlight = YES;
        if (plan.miniRecordToReplace != nil) {
            // B21 (2026-10-22): the retired Mini has no window left to say so;
            // one haptic marks that another App took its slot. Nothing else
            // changes: no banner, no slot to recover it from.
            UIImpactFeedbackGenerator *feedback = [[UIImpactFeedbackGenerator alloc]
                initWithStyle:UIImpactFeedbackStyleMedium];
            [feedback impactOccurred];
        }
        [victim closeActiveWindowWithReason:plan.miniRecordToReplace != nil ?
            @"mini-role-replacement" : @"interactive-role-replacement"];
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
            [self.routingComponent serviceFacadeForBundleIdentifier:bundleIdentifier];
        targetWorker.context.operationRequestIdentifier = operationIdentifier;
        targetWorker.context.notificationRequestIdentifier = requestIdentifier;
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
        self.routingComponent.pendingOpeningDemotedBundleIdentifier =
            plan.interactiveRecordToMount.bundleIdentifier;
    }

    if (plan.kind == MFSmallWindowSessionSelectionFocusExisting) {
        MFSmallWindowSessionRecord *record = plan.existingRecord;
        MFSmallWindowService *worker = [self.routingComponent serviceFacadeForBundleIdentifier:record.bundleIdentifier];
        MFSmallWindowCoordinator *coordinator =
            (MFSmallWindowCoordinator *)worker.context.coordinator;
        if (worker != nil && coordinator == nil &&
            record.presentation == MFSmallWindowSessionPresentationNone &&
            record.workspaceFullRetained) {
            if ([self.routingComponent.pendingInitialMiniBundleIdentifier
                    isEqualToString:bundleIdentifier]) {
                worker.context.interactiveShrink = self.routingComponent.interactiveShrink;
                worker.context.pendingInitialPresentation =
                    MFSmallWindowInitialPresentationMini;
                worker.context.pendingMiniAnchorSide =
                    (MFSmallWindowMiniAnchorSide)self.routingComponent.pendingInitialMiniAnchorSide;
                worker.context.pendingMiniAnchorSideValid = YES;
                self.routingComponent.pendingInitialMiniBundleIdentifier = nil;
            }
            record.transitionInFlight = YES;
            worker.context.transitionInFlight = YES;
            record.underlayBundleIdentifier = @"com.apple.springboard";
            worker.context.activeRequestWorkspaceSourceBundleIdentifier =
                record.underlayBundleIdentifier;
            worker.context.operationRequestIdentifier = operationIdentifier;
        worker.context.notificationRequestIdentifier = requestIdentifier;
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
            self.routingComponent.sessionRegistry.focusedRecord;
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
                    [worker.context.presenter
                        setNextMiniEntryRestoresExistingCenter];
                    uiRestored = [coordinator minimizeWithError:&localError];
                    if (!uiRestored) {
                        [worker.context.presenter
                            clearPendingMiniAnchorOverride];
                    }
                }
            } else if (originalPresentation ==
                    MFSmallWindowSessionPresentationEdgeHidden) {
                if (coordinator.state == MFSmallWindowStateLightweight ||
                    coordinator.state == MFSmallWindowStateMini) {
                    uiRestored = [coordinator hideAtEdgeWithError:&localError];
                }
            } else {
                uiRestored = NO;
            }
            BOOL registryRestored = uiRestored &&
                [self.routingComponent.sessionRegistry updateRecord:record
                                      presentation:originalPresentation
                                             error:&localError];
            if (registryRestored && previousFocusedRecord != nil &&
                previousFocusedRecord != record) {
                registryRestored = [self.routingComponent.sessionRegistry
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
        if (restored && (coordinator.state == MFSmallWindowStateMini ||
                         coordinator.state == MFSmallWindowStateEdgeHidden)) {
            // Explicit activation restores this Edge directly; it never takes
            // the existing Mini's global input owner during an intermediate role.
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
        BOOL registryCommitted = [self.routingComponent.sessionRegistry updateRecord:record
                                    presentation:
                MFSmallWindowSessionPresentationLightweight
                                           error:&registryError] &&
            [self.routingComponent.sessionRegistry markRecordFocused:record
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
        worker.context.operationRequestIdentifier = operationIdentifier;
        worker.context.notificationRequestIdentifier = requestIdentifier;
        [self stageNotificationConversationIdentifier:conversationIdentifier
                                             forWorker:worker];
        [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                 reason:@"focused-existing"];
        return;
    }

    NSError *admissionError = nil;
    MFSmallWindowSessionRecord *record =
        [self.routingComponent.sessionRegistry admitBundleIdentifier:bundleIdentifier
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
        initWorkerWithBundleIdentifier:bundleIdentifier router:self.rootService];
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
    if ([self.routingComponent.pendingInitialMiniBundleIdentifier
            isEqualToString:bundleIdentifier]) {
        worker.context.pendingInitialPresentation =
            MFSmallWindowInitialPresentationMini;
        worker.context.pendingMiniAnchorSide = (MFSmallWindowMiniAnchorSide)self.routingComponent.pendingInitialMiniAnchorSide;
        worker.context.pendingMiniAnchorSideValid = YES;
        self.routingComponent.pendingInitialMiniBundleIdentifier = nil;
    }
    MFSmallWindowWorker *workerComponent = worker.workerComponent;
    if (workerComponent != nil &&
        [workerComponent.bundleIdentifier isEqualToString:bundleIdentifier]) {
        [workerComponent bindServiceFacade:worker];
        [self.routingComponent registerWorker:workerComponent];
    }
    if (worker.workerComponent != nil) {
        [self.routerComponent registerWorker:worker.workerComponent];
    }
    worker.context.operationRequestIdentifier = operationIdentifier;
    worker.context.notificationRequestIdentifier = requestIdentifier;
    [self stageNotificationConversationIdentifier:conversationIdentifier
                                         forWorker:worker];
    if ([self.routingComponent.interactiveShrink.bundleIdentifier isEqualToString:bundleIdentifier]) {
        worker.context.interactiveShrink = self.routingComponent.interactiveShrink;
    }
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
    if ((self.routingComponent.transitionRequiresGeneration && expectedGeneration == 0) ||
        (expectedGeneration > 0 &&
         self.routingComponent.transitionGeneration != expectedGeneration)) {
        NSLog(@"[MeiFlow] small-window router stage=stale-generation-finish-ignored bundle=%@ active=%@ expectedGeneration=%lu activeGeneration=%lu reason=%@",
              bundleIdentifier ?: @"",
              self.routingComponent.transitionBundleIdentifier ?: @"",
              (unsigned long)expectedGeneration,
              (unsigned long)self.routingComponent.transitionGeneration,
              reason ?: @"");
        return;
    }
    if (self.routingComponent.transitionBundleIdentifier.length > 0 &&
        bundleIdentifier.length > 0 &&
        ![self.routingComponent.transitionBundleIdentifier isEqualToString:bundleIdentifier]) {
        NSLog(@"[MeiFlow] small-window router stage=stale-finish-ignored bundle=%@ active=%@ reason=%@",
              bundleIdentifier, self.routingComponent.transitionBundleIdentifier, reason ?: @"");
        return;
    }
    if (self.routingComponent.pendingOpeningDemotedBundleIdentifier.length > 0) {
        if ([reason isEqualToString:@"floating-owner-committed"]) {
            self.routingComponent.pendingOpeningDemotedBundleIdentifier = nil;
        } else {
            [self rollbackPendingOpeningDemotionWithReason:reason];
        }
    }
    if ([self.routingComponent.pendingInitialMiniBundleIdentifier
            isEqualToString:bundleIdentifier]) {
        self.routingComponent.pendingInitialMiniBundleIdentifier = nil;
    }
    NSLog(@"[MeiFlow] small-window router stage=transition-finished bundle=%@ reason=%@ registry=%@",
          bundleIdentifier ?: @"", reason ?: @"", self.routingComponent.sessionRegistry.diagnosticSnapshot);
    NSString *notificationRequestIdentifier =
        self.routingComponent.routerTransitionNotificationRequestIdentifier;
    BOOL replacementReplayPending = NO;
    BOOL victimClosedSuccessfully = [reason isEqualToString:@"closed"] ||
        [reason isEqualToString:@"closed-keepalive"];
    if (!victimClosedSuccessfully) {
        NSIndexSet *failedContinuations = [self.routingComponent.pendingOpenRequests
            indexesOfObjectsPassingTest:^BOOL(NSDictionary *request,
                __unused NSUInteger index, __unused BOOL *stop) {
            return [request[@"internalReplacementReplay"] boolValue] &&
                [request[@"bundleIdentifier"] isEqualToString:bundleIdentifier];
        }];
        [self.routingComponent.pendingOpenRequests removeObjectsAtIndexes:failedContinuations];
    }
    if (victimClosedSuccessfully && notificationRequestIdentifier.length > 0 &&
        [self.routingComponent.activeNotificationOutcome.requestIdentifier
            isEqualToString:notificationRequestIdentifier]) {
        for (NSDictionary<NSString *, id> *request in self.routingComponent.pendingOpenRequests) {
            if ([request[@"internalReplacementReplay"] boolValue] &&
                [request[@"bundleIdentifier"] isEqual:bundleIdentifier] &&
                [request[@"notificationRequestIdentifier"]
                    isEqual:notificationRequestIdentifier]) {
                replacementReplayPending = YES;
                break;
            }
        }
    }
    // A successful victim close completes only the prerequisite. Its exact
    // still-current target replay owns the eventual window/result completion.
    if (!replacementReplayPending &&
        !self.routingComponent.activeNotificationOutcome.windowCommitted) {
        [self finishNotificationRequestWithIdentifier:
            notificationRequestIdentifier reason:reason ?: @"window-not-committed"
            superseded:NO];
    }
    self.routingComponent.routerTransitionNotificationRequestIdentifier = nil;
    self.routingComponent.transitionInFlight = NO;
    self.routingComponent.transitionBundleIdentifier = nil;
    self.routingComponent.transitionRequiresGeneration = NO;
    [self.routingComponent.launcherController setHiddenForActiveWindow:NO];
    [self.routingComponent.launcherController setInputSuppressedForTransition:NO];
    [self persistRootActiveSessionIndex];
    [self drainPendingRouterRequest];
}

- (void)rollbackPendingOpeningDemotionWithReason:(NSString *)reason {
    NSString *bundleIdentifier =
        self.routingComponent.pendingOpeningDemotedBundleIdentifier;
    self.routingComponent.pendingOpeningDemotedBundleIdentifier = nil;
    if (bundleIdentifier.length == 0) {
        return;
    }
    MFSmallWindowSessionRecord *record =
        [self.routingComponent.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
    MFSmallWindowService *worker = [self.routingComponent serviceFacadeForBundleIdentifier:bundleIdentifier];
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
        BOOL presenterRestored = coordinator.state == MFSmallWindowStateMini;
        if (!presenterRestored) {
            [worker.context.presenter
                setNextMiniEntryRestoresExistingCenter];
            presenterRestored = [coordinator
                minimizeWithError:&sourceRestoreError];
            if (!presenterRestored) {
                [worker.context.presenter clearPendingMiniAnchorOverride];
            }
        }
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
    if (self.routingComponent.transitionInFlight) {
        return;
    }
    if ([self beginNextPendingRouterClose]) {
        return;
    }
    if (!MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES)) {
        self.routingComponent.pendingRoleRequest = nil;
        [self supersedePendingOpenContinuationsWithReason:@"rejected-disabled"];
        return;
    }
    if ([self drainPendingRoleRequest]) return;
    if (self.routingComponent.pendingOpenRequests.count == 0) {
        [self drainPendingLauncherIntentForReason:@"router-queue-empty"];
        return;
    }
    if ([self floatingIntentDeferralReason].length > 0) return;
    NSDictionary<NSString *, id> *request = self.routingComponent.pendingOpenRequests.firstObject;
    [self.routingComponent.pendingOpenRequests removeObjectAtIndex:0];
    NSString *bundleIdentifier =
        [request[@"bundleIdentifier"] isKindOfClass:NSString.class] ?
            request[@"bundleIdentifier"] : @"";
    MFSmallWindowRequestSource source =
        (MFSmallWindowRequestSource)[request[@"source"] unsignedIntegerValue];
    NSString *conversationIdentifier =
        [request[@"conversationIdentifier"] isKindOfClass:NSString.class] ?
            request[@"conversationIdentifier"] : nil;
    if (source == MFSmallWindowRequestSourceFullscreenShrink) {
        MFSmallWindowInteractiveShrink *previousInteraction = self.routingComponent.interactiveShrink;
        MFSmallWindowInteractiveShrink *queuedInteraction =
            [request[@"interactiveShrink"] isKindOfClass:MFSmallWindowInteractiveShrink.class]
                ? request[@"interactiveShrink"] : nil;
        if (![queuedInteraction.bundleIdentifier isEqualToString:bundleIdentifier]) {
            queuedInteraction = nil;
        }
        self.routingComponent.interactiveShrink = queuedInteraction;
        [self routeFullscreenShrinkBundleIdentifier:bundleIdentifier
                                         anchorSide:
            (MFSmallWindowMiniAnchorSide)[request[@"anchorSide"] integerValue]];
        if (self.routingComponent.interactiveShrink == queuedInteraction) self.routingComponent.interactiveShrink = previousInteraction;
        return;
    }
    [self routeOpenBundleIdentifier:bundleIdentifier
                         fromSource:source
             conversationIdentifier:conversationIdentifier
      notificationRequestIdentifier:
        MFSmallWindowOptionalRequestIdentifier(request[@"notificationRequestIdentifier"])
         operationRequestIdentifier:
        MFSmallWindowOptionalRequestIdentifier(request[@"operationRequestIdentifier"])];
}

- (BOOL)enqueueLatestPendingOpenRequest:
        (NSDictionary<NSString *, id> *)request {
    NSString *bundleIdentifier = request[@"bundleIdentifier"];
    if (!self.routerMode || ![bundleIdentifier isKindOfClass:NSString.class] ||
        bundleIdentifier.length == 0) return NO;
    // Internal replacement replay has no independent priority once a newer
    // target is admitted. The victim's already-issued close stays in flight.
    [self.routingComponent.pendingOpenRequests removeAllObjects];
    [self.routingComponent.pendingOpenRequests addObject:[request copy]];
    for (MFSmallWindowService *worker in self.routingComponent.serviceFacadeWorkersSnapshot) {
        [worker.context cancelPendingWorkspaceRestorationWithReason:
            @"superseded-by-open-request"];
    }
    NSLog(@"[MeiFlow] small-window router stage=request-coalesced bundle=%@ active=%@ latestWins=1 pending=%lu",
          bundleIdentifier, self.routingComponent.transitionBundleIdentifier ?: @"",
          (unsigned long)self.routingComponent.pendingOpenRequests.count);
    return YES;
}

- (void)enqueueCloseForRecord:(MFSmallWindowSessionRecord *)record reason:(NSString *)reason {
    MFSmallWindowSessionContext *context = record.sessionContext;
    NSString *contextIdentifier = context.contextIdentifier;
    if (!self.routerMode || record.bundleIdentifier.length == 0 ||
        record.recordIdentifier.length == 0 || contextIdentifier.length == 0) return;
    for (NSDictionary *pending in self.routingComponent.pendingCloseRequests) {
        if ([pending[@"bundleIdentifier"] isEqualToString:record.bundleIdentifier] &&
            [pending[@"recordIdentifier"] isEqualToString:record.recordIdentifier] &&
            [pending[@"contextIdentifier"] isEqualToString:contextIdentifier]) return;
    }
    [self.routingComponent.pendingCloseRequests addObject:@{
        @"bundleIdentifier": record.bundleIdentifier,
        @"recordIdentifier": record.recordIdentifier,
        @"contextIdentifier": contextIdentifier,
        @"reason": reason ?: @"external-request"
    }];
    // The close remains mandatory even if cancelling old restoration finishes
    // its failure report and drains the router before this call returns.
    for (MFSmallWindowService *owner in self.routingComponent.serviceFacadeWorkersSnapshot) {
        [owner.context cancelPendingWorkspaceRestorationWithReason:
            @"superseded-by-close-intent"];
    }
}

- (BOOL)beginNextPendingRouterClose {
    while (self.routingComponent.pendingCloseRequests.count > 0) {
        NSDictionary<NSString *, NSString *> *request =
            self.routingComponent.pendingCloseRequests.firstObject;
        NSString *bundleIdentifier = request[@"bundleIdentifier"] ?: @"";
        MFSmallWindowService *worker = [self.routingComponent serviceFacadeForBundleIdentifier:bundleIdentifier];
        MFSmallWindowSessionRecord *record =
            [self.routingComponent.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
        if (worker == nil || record == nil || record.sessionContext != worker.context ||
            ![record.recordIdentifier isEqualToString:request[@"recordIdentifier"]] ||
            ![worker.context.contextIdentifier isEqualToString:request[@"contextIdentifier"]]) {
            [self.routingComponent.pendingCloseRequests removeObjectAtIndex:0];
            continue;
        }
        // An external owner may already be detaching this coordinator without
        // owning the current router slot. Its completion will drain us again.
        if (worker.context.coordinator.state == MFSmallWindowStateClosing) return YES;
        [self.routingComponent.pendingCloseRequests removeObjectAtIndex:0];
        self.routingComponent.transitionInFlight = YES;
        self.routingComponent.transitionBundleIdentifier = bundleIdentifier;
        self.routingComponent.transitionGeneration += 1;
        self.routingComponent.transitionRequiresGeneration = NO;
        record.transitionInFlight = YES;
        worker.context.transitionInFlight = YES;
        [self reconcileKeyboardExternalizationStateForReason:
            @"router-close-transition-started"];
        [self.routingComponent.launcherController setInputSuppressedForTransition:YES];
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
        [self.routingComponent.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
    if (bundleIdentifier.length == 0 || record == nil ||
        record.sessionContext != worker.context ||
        [self.routingComponent serviceFacadeForBundleIdentifier:bundleIdentifier] != worker) {
        return;
    }
    // Check exact worker/context ownership before changing any queued intent.
    // A late close from an old incarnation must be completely state-neutral.
    BOOL explicitClose = [reason isEqualToString:@"manual-control"] ||
        [reason isEqualToString:@"external-request"];
    if (explicitClose) {
        self.routingComponent.pendingRoleRequest = nil;
        [self supersedePendingOpenContinuationsWithReason:reason];
    } else if ([self.routingComponent.pendingRoleRequest[@"bundleIdentifier"]
            isEqualToString:bundleIdentifier]) {
        self.routingComponent.pendingRoleRequest = nil;
    }
    [self enqueueCloseForRecord:record reason:reason];
    if (!self.routingComponent.transitionInFlight) {
        [self beginNextPendingRouterClose];
    }
}
