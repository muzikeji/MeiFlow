- (void)performOpenBundleIdentifier:(NSString *)bundleIdentifier
                         fromSource:(MFSmallWindowRequestSource)source {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self performOpenBundleIdentifier:bundleIdentifier fromSource:source];
        });
        return;
    }
    if (self.routerMode || bundleIdentifier.length == 0 ||
        ![self.context matchesBundleIdentifier:bundleIdentifier]) {
        NSLog(@"[MeiFlow] small-window worker stage=bundle-context-rejected requested=%@ context=%@",
              bundleIdentifier ?: @"", self.context.bundleIdentifier ?: @"");
        return;
    }
    if (!MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES)) {
        [self beginReportForBundleIdentifier:bundleIdentifier source:source];
        [self recordReportEvent:@"rejected-disabled" details:nil terminal:YES];
        return;
    }
    if (self.context.ownerResolutionInFlight) {
        [self recordReportEvent:@"open-owner-resolution-coalesced-or-rejected"
                        details:@{
            @"activeGeneration": @(self.context.ownerResolutionGeneration),
            @"requestedBundleIdentifier": bundleIdentifier,
            @"reason": @"single-owner-resolution-in-flight"
        }
                       terminal:NO];
        return;
    }
    if (self.context.openTransaction.isInFlight) {
        MFSmallWindowOpenBeginDisposition disposition =
            [self.context.openTransaction
                beginWithBundleIdentifier:bundleIdentifier
                  expectedSceneIdentifier:
                    self.context.openTransaction.expectedSceneIdentifier
                       expectedSceneToken:
                    self.context.openTransaction.expectedSceneToken
                      expectedHandleToken:
                    self.context.openTransaction.expectedHandleToken
               expectedClientProcessToken:
                    self.context.openTransaction.expectedClientProcessToken
                                   atDate:[NSDate date]
                                  timeout:30.0];
        [self recordReportEvent:@"open-request-coalesced-or-rejected"
                        details:@{
            @"disposition":
                MFSmallWindowOpenBeginDispositionName(disposition),
            @"openTransaction": [self.context.openTransaction
                diagnosticSnapshotAtDate:[NSDate date]],
            @"generationReplaced": @NO
        }
                       terminal:NO];
        return;
    }
    if (self.context.coordinator != nil &&
        self.context.coordinator.state != MFSmallWindowStateClosed) {
        // A worker never arbitrates an already-visible presentation.  Mini
        // restore, Edge restore, role exchange, and same-App focus all belong
        // to the root Registry transaction; a late direct worker call must be
        // rejected rather than mutating UIKit ahead of Registry state.
        [self recordReportEvent:@"worker-direct-active-open-rejected"
                        details:@{
            @"source": MFSmallWindowRequestSourceName(source),
            @"state": MFSmallWindowStateName(
                self.context.coordinator.state),
            @"requiresRootRouterTransaction": @YES
        }
                       terminal:NO];
        return;
    }

    [self beginReportForBundleIdentifier:bundleIdentifier source:source];
    self.context.workspaceColdLaunchGeneration += 1;
    self.context.workspaceColdLaunchScheduleGeneration += 1;
    self.context.workspaceColdLaunchStartedAt = nil;
    self.context.activeOpenUsesWorkspaceColdLaunch = NO;
    self.context.workspaceActivationStartedWithExistingScene = NO;
    self.context.workspaceColdLaunchRequestSource = source;
    self.context.ownerResolutionGeneration += 1;
    self.context.ownerResolutionInFlight = YES;
    self.context.ownerResolutionLastFrontmostState =
        MFFrontmostApplicationResolutionStateUnresolved;
    self.context.ownerResolutionLastFrontmostBundleIdentifier = @"";
    self.context.ownerResolutionStableFrontmostSampleCount = 0;
    [self resolveOpenOwnerForBundleIdentifier:bundleIdentifier
                                   fromSource:source
                                   generation:self.context.ownerResolutionGeneration
                                      attempt:0];
}

- (void)resolveOpenOwnerForBundleIdentifier:(NSString *)bundleIdentifier
                                  fromSource:(MFSmallWindowRequestSource)source
                                  generation:(NSUInteger)generation
                                     attempt:(NSUInteger)attempt {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self resolveOpenOwnerForBundleIdentifier:bundleIdentifier
                                           fromSource:source
                                           generation:generation
                                              attempt:attempt];
        });
        return;
    }
    if (!self.context.ownerResolutionInFlight ||
        self.context.ownerResolutionGeneration != generation) {
        return;
    }
    if (bundleIdentifier.length == 0 || self.context.coordinator != nil ||
        self.context.activeReport == nil) {
        self.context.ownerResolutionInFlight = NO;
        return;
    }

    NSString *frontmostBundleIdentifier = @"";
    NSDictionary<NSString *, id> *frontmostDetails = nil;
    MFFrontmostApplicationResolutionState frontmostState =
        MFResolveFrontmostApplication(
            &frontmostBundleIdentifier,
            &frontmostDetails
        );
    frontmostBundleIdentifier = frontmostBundleIdentifier ?: @"";

    id targetScene = nil;
    id targetHandle = nil;
    id targetClientProcess = nil;
    NSDictionary<NSString *, id> *identity = nil;
    BOOL uniqueIdentity = MFResolveUniqueApplicationSceneIdentity(
        bundleIdentifier,
        &targetScene,
        &targetHandle,
        &targetClientProcess,
        &identity
    );
    identity = identity ?: @{};
    NSDictionary<NSString *, id> *lifecycle =
        MFApplicationSceneLifecycleSnapshot(targetScene) ?: @{};
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    id<MFHostedSceneSession> retainedSession =
        root.retainedBackgroundTasks[bundleIdentifier];
    id retainedScene = [retainedSession respondsToSelector:
        @selector(sceneObject)] ? retainedSession.sceneObject : nil;
    id retainedHandle = [retainedSession respondsToSelector:
        @selector(sceneHandleObject)] ? retainedSession.sceneHandleObject : nil;
    NSString *retainedProcessToken =
        MFSmallWindowSessionProcessToken(retainedSession);
    NSString *targetProcessToken =
        MFSmallWindowObjectToken(targetClientProcess);
    BOOL exactRetainedBackgroundTask = retainedSession != nil &&
        [retainedSession.bundleIdentifier isEqualToString:bundleIdentifier] &&
        uniqueIdentity && retainedScene == targetScene &&
        retainedHandle == targetHandle && retainedProcessToken.length > 0 &&
        [retainedProcessToken isEqualToString:targetProcessToken];

    BOOL sameFrontmostSample =
        self.context.ownerResolutionLastFrontmostState == frontmostState &&
        [self.context.ownerResolutionLastFrontmostBundleIdentifier
            isEqualToString:frontmostBundleIdentifier];
    self.context.ownerResolutionStableFrontmostSampleCount = sameFrontmostSample ?
        self.context.ownerResolutionStableFrontmostSampleCount + 1 : 1;
    self.context.ownerResolutionLastFrontmostState = frontmostState;
    self.context.ownerResolutionLastFrontmostBundleIdentifier =
        frontmostBundleIdentifier;

    MFApplicationSceneHandlesResolutionState handlesState =
        (MFApplicationSceneHandlesResolutionState)
            [identity[@"handlesResolutionStateValue"] unsignedIntegerValue];
    BOOL noOwnerGetterException =
        ![identity[@"exceptionName"] isKindOfClass:NSString.class] ||
        [identity[@"exceptionName"] length] == 0;
    BOOL exactNilGetterSample = handlesState ==
            MFApplicationSceneHandlesResolutionStateGetterSucceededNil &&
        [identity[@"managerContractComplete"] boolValue] &&
        [identity[@"managerGetterInvoked"] boolValue] &&
        [identity[@"managerClassMatches"] boolValue] &&
        [identity[@"handlesContractComplete"] boolValue] &&
        [identity[@"handlesGetterInvoked"] boolValue] &&
        [identity[@"handlesReturnedNil"] boolValue] &&
        noOwnerGetterException;
    BOOL frontmostResolved = frontmostState !=
        MFFrontmostApplicationResolutionStateUnresolved;
    BOOL frontmostIsTarget = frontmostState ==
            MFFrontmostApplicationResolutionStateApplication &&
        [frontmostBundleIdentifier isEqualToString:bundleIdentifier];
    NSMutableDictionary<NSString *, id> *resolutionDetails =
        [@{
            @"attempt": @(attempt),
            @"maximumRetries":
                @(MFSmallWindowMaximumOwnerResolutionRetries),
            @"frontmostResolution": frontmostDetails ?: @{},
            @"frontmostResolutionState":
                MFFrontmostApplicationResolutionStateName(frontmostState),
            @"frontmostBundleIdentifier": frontmostBundleIdentifier,
            @"frontmostStableSampleCount":
                @(self.context.ownerResolutionStableFrontmostSampleCount),
            @"targetIdentity": identity,
            @"targetLifecycle": lifecycle,
            @"handlesResolutionState":
                MFApplicationSceneHandlesResolutionStateName(handlesState),
            @"exactNilGetterSample": @(exactNilGetterSample),
            @"uniqueIdentityComplete": @(uniqueIdentity),
            @"exactRetainedBackgroundTask": @(
                exactRetainedBackgroundTask),
            @"floatingPresenterCreated": @NO,
            @"openTransactionStarted": @NO,
            @"callsSceneEntityInitializer": @NO,
            @"callsFrontBoardSceneFactory": @NO
        } mutableCopy];

    MFSmallWindowOwnerResolutionDisposition earlyDisposition =
        MFSmallWindowClassifyOwnerResolution(
            frontmostState,
            frontmostIsTarget,
            handlesState,
            exactNilGetterSample,
            attempt,
            MFSmallWindowMaximumOwnerResolutionRetries,
            self.context.ownerResolutionStableFrontmostSampleCount,
            NO,
            0,
            NO,
            NO
        );
    if (earlyDisposition ==
            MFSmallWindowOwnerResolutionDispositionRetry) {
        resolutionDetails[@"retryDelaySeconds"] =
            @(MFSmallWindowOwnerResolutionRetryInterval);
        resolutionDetails[@"reason"] =
            @"exact-owner-getter-succeeded-with-transient-nil";
        [self recordReportEvent:@"open-owner-resolution-retry-scheduled"
                        details:[resolutionDetails copy]
                       terminal:NO];
        dispatch_after(dispatch_time(
            DISPATCH_TIME_NOW,
            (int64_t)(MFSmallWindowOwnerResolutionRetryInterval *
                NSEC_PER_SEC)
        ), dispatch_get_main_queue(), ^{
            [self resolveOpenOwnerForBundleIdentifier:bundleIdentifier
                                           fromSource:source
                                           generation:generation
                                              attempt:attempt + 1];
        });
        return;
    }

    BOOL handlesEnumerable = handlesState ==
        MFApplicationSceneHandlesResolutionStateEnumerable;
    BOOL enumerationComplete = handlesEnumerable &&
        [identity[@"enumerationStarted"] boolValue] &&
        [identity[@"enumerationCompleted"] boolValue] &&
        [identity[@"handleContractFailureCount"] unsignedIntegerValue] == 0 &&
        noOwnerGetterException;
    NSUInteger targetHandleCount =
        [identity[@"targetHandleCount"] unsignedIntegerValue];
    BOOL targetSceneAuthoritativelyAbsent = enumerationComplete &&
        targetHandleCount == 0;
    BOOL lifecycleComplete = uniqueIdentity &&
        [lifecycle[@"evidenceComplete"] boolValue];
    BOOL targetSceneForeground = lifecycleComplete &&
        [lifecycle[@"foreground"] boolValue] &&
        ![lifecycle[@"backgrounded"] boolValue] &&
        [lifecycle[@"contentState"] integerValue] == 2;
    BOOL targetSceneSafelyNotForeground = lifecycleComplete &&
        [lifecycle[@"workspaceFullReleased"] boolValue];
    MFSmallWindowOwnerResolutionDisposition ownerDisposition =
        MFSmallWindowClassifyOwnerResolution(
            frontmostState,
            frontmostIsTarget,
            handlesState,
            exactNilGetterSample,
            attempt,
            MFSmallWindowMaximumOwnerResolutionRetries,
            self.context.ownerResolutionStableFrontmostSampleCount,
            enumerationComplete,
            targetHandleCount,
            targetSceneForeground,
            targetSceneSafelyNotForeground
        );
    BOOL providerResolutionPending = ownerDisposition ==
        MFSmallWindowOwnerResolutionDispositionProviderPending;
    BOOL targetFullscreenOwner = ownerDisposition ==
        MFSmallWindowOwnerResolutionDispositionWorkspaceFull &&
        !exactRetainedBackgroundTask;
    BOOL exactExistingBackgroundTask =
        !exactRetainedBackgroundTask && uniqueIdentity &&
        targetSceneSafelyNotForeground && ownerDisposition ==
            MFSmallWindowOwnerResolutionDispositionExistingNotForeground;
    BOOL safeOrdinaryOwner =
        exactRetainedBackgroundTask ||
        ownerDisposition ==
            MFSmallWindowOwnerResolutionDispositionProviderPending ||
        ownerDisposition ==
            MFSmallWindowOwnerResolutionDispositionSceneAbsent ||
        ownerDisposition ==
            MFSmallWindowOwnerResolutionDispositionExistingNotForeground;
    resolutionDetails[@"ownerDispositionValue"] = @(ownerDisposition);

    NSString *rejectionReason = @"";
    if (!frontmostResolved) {
        rejectionReason = @"frontmost-owner-unresolved";
    } else if (handlesState ==
            MFApplicationSceneHandlesResolutionStateUnavailable) {
        rejectionReason = @"external-handles-contract-unavailable";
    } else if (handlesState ==
            MFApplicationSceneHandlesResolutionStateGetterSucceededNil &&
            !exactNilGetterSample) {
        rejectionReason = @"external-handles-nil-without-exact-contract";
    } else if (exactNilGetterSample && !providerResolutionPending) {
        rejectionReason = frontmostIsTarget ?
            @"target-frontmost-with-unresolved-scene-owner" :
            @"owner-state-did-not-stabilize-after-bounded-retry";
    } else if (handlesEnumerable && !enumerationComplete) {
        rejectionReason = @"external-handles-enumeration-incomplete";
    } else if (targetHandleCount > 1) {
        rejectionReason = @"multiple-target-scene-handles";
    } else if (ownerDisposition ==
            MFSmallWindowOwnerResolutionDispositionReject) {
        rejectionReason = @"workspace-owner-state-not-authoritative";
    }

    resolutionDetails[@"providerResolutionPending"] =
        @(providerResolutionPending);
    resolutionDetails[@"targetSceneAuthoritativelyAbsent"] =
        @(targetSceneAuthoritativelyAbsent);
    resolutionDetails[@"targetSceneForeground"] =
        @(targetSceneForeground);
    resolutionDetails[@"targetSceneSafelyNotForeground"] =
        @(targetSceneSafelyNotForeground);
    resolutionDetails[@"targetFullscreenOwner"] =
        @(targetFullscreenOwner);
    resolutionDetails[@"exactExistingBackgroundTask"] =
        @(exactExistingBackgroundTask);
    resolutionDetails[@"safeOrdinaryOwner"] = @(safeOrdinaryOwner);

    if (rejectionReason.length > 0) {
        self.context.ownerResolutionInFlight = NO;
        resolutionDetails[@"reason"] = rejectionReason;
        resolutionDetails[@"ownerDecision"] = @"fail-closed";
        [self recordReportEvent:@"open-owner-classification-rejected"
                        details:[resolutionDetails copy]
                       terminal:YES];
        return;
    }

    NSString *sceneIdentifier = uniqueIdentity &&
        [identity[@"sceneIdentifier"] isKindOfClass:NSString.class] ?
            identity[@"sceneIdentifier"] : @"";
    NSString *sceneToken = uniqueIdentity ?
        MFSmallWindowObjectToken(targetScene) : @"";
    NSString *handleToken = uniqueIdentity ?
        MFSmallWindowObjectToken(targetHandle) : @"";
    NSString *clientProcessToken = uniqueIdentity ?
        MFSmallWindowObjectToken(targetClientProcess) : @"";
    MFSmallWindowOpenBeginDisposition disposition =
        [self.context.openTransaction
            beginWithBundleIdentifier:bundleIdentifier
              expectedSceneIdentifier:sceneIdentifier
                   expectedSceneToken:sceneToken
                  expectedHandleToken:handleToken
           expectedClientProcessToken:clientProcessToken
                               atDate:[NSDate date]
                              timeout:30.0];
    resolutionDetails[@"openBeginDisposition"] =
        MFSmallWindowOpenBeginDispositionName(disposition);
    if (disposition != MFSmallWindowOpenBeginDispositionStarted) {
        self.context.ownerResolutionInFlight = NO;
        resolutionDetails[@"reason"] = @"open-transaction-rejected";
        resolutionDetails[@"ownerDecision"] = @"fail-closed";
        [self recordReportEvent:@"open-transaction-rejected"
                        details:[resolutionDetails copy]
                       terminal:YES];
        return;
    }

    self.context.activeRequestStartedFromTargetFullscreen = targetFullscreenOwner;
    self.context.activeOpenUsesSceneSurfaceHandoff = targetFullscreenOwner;
    self.context.activeRequestWorkspaceSourceBundleIdentifier =
        frontmostState == MFFrontmostApplicationResolutionStateApplication ?
            frontmostBundleIdentifier : @"";
    BOOL exactHotSceneTransfer = targetFullscreenOwner ||
        exactRetainedBackgroundTask || exactExistingBackgroundTask;
    BOOL requiresWorkspaceColdLaunch = !targetFullscreenOwner &&
        !exactRetainedBackgroundTask && !exactExistingBackgroundTask;
    BOOL requiresWorkspaceWarmActivation =
        exactRetainedBackgroundTask || exactExistingBackgroundTask;
    BOOL requiresWorkspaceActivation = requiresWorkspaceColdLaunch ||
        requiresWorkspaceWarmActivation;
    self.context.expectedDemotionScene = exactHotSceneTransfer ?
        targetScene : nil;
    self.context.expectedDemotionHandle = exactHotSceneTransfer ?
        targetHandle : nil;
    self.context.expectedDemotionClientProcess = exactHotSceneTransfer ?
        targetClientProcess : nil;

    MFSmallWindowUnderlayPolicy underlayPolicy =
        frontmostState == MFFrontmostApplicationResolutionStateHome ||
        targetFullscreenOwner || exactRetainedBackgroundTask
            ? MFSmallWindowUnderlayPolicyHome
            : MFSmallWindowUnderlayPolicyPreserveCurrentApp;
    self.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
        targetFullscreenOwner ? MFSmallWindowSurfaceOwnerWorkspaceFull :
            MFSmallWindowSurfaceOwnerNone,
        underlayPolicy
    );
    self.context.surfaceLeaseBundleIdentifier = bundleIdentifier;
    BOOL leasePrepared = MFSmallWindowSurfaceLeaseIsValid(
        [self.context surfaceLeasePointer]);
    if (!requiresWorkspaceActivation) {
        self.context.surfaceLeaseGeneration += 1;
        leasePrepared = MFSmallWindowSurfaceLeaseBeginTransfer(
            [self.context surfaceLeasePointer],
            MFSmallWindowSurfaceOwnerMeiFlowFloating,
            underlayPolicy,
            self.context.surfaceLeaseGeneration
        );
    }
    if (!leasePrepared) {
        self.context.ownerResolutionInFlight = NO;
        [self finishOpenTransactionWithFailureReason:
            @"floating-surface-lease-prepare-failed"];
        resolutionDetails[@"reason"] =
            @"floating-surface-lease-prepare-failed";
        resolutionDetails[@"surfaceLease"] =
            MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier);
        [self recordReportEvent:@"floating-surface-lease-prepare-failed"
                        details:[resolutionDetails copy]
                       terminal:YES];
        return;
    }

    self.context.ownerResolutionInFlight = NO;
    NSString *ownerDecision = targetFullscreenOwner ? @"workspace-full" :
        (requiresWorkspaceWarmActivation ?
            @"workspace-warm-activation" : @"workspace-cold-launch");
    resolutionDetails[@"ownerDecision"] = ownerDecision;
    resolutionDetails[@"ownerDecisionReason"] = targetFullscreenOwner ?
        @"same-target-workspace-owner-will-transfer-exact-scene" :
        (requiresWorkspaceWarmActivation ?
            @"exact-background-scene-will-use-system-workspace-activation-before-handoff" :
        @"system-workspace-will-create-or-resume-the-only-scene-before-floating-owner-transfer");
    resolutionDetails[@"workspaceColdLaunchRequired"] = @(
        requiresWorkspaceColdLaunch);
    resolutionDetails[@"workspaceWarmActivationRequired"] = @(
        requiresWorkspaceWarmActivation);
    resolutionDetails[@"legacyBackgroundExactPresenterAllowed"] = @NO;
    resolutionDetails[@"directColdSceneFactoryAllowed"] = @NO;
    resolutionDetails[@"openTransactionStarted"] = @YES;
    resolutionDetails[@"surfaceLease"] =
        MFSmallWindowSurfaceLeaseSnapshot(
            [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier);
    [self recordReportEvent:@"open-owner-classified"
                    details:[resolutionDetails copy]
                   terminal:NO];
    NSLog(@"[MeiFlow] small-window evidence stage=owner-route-decision-v135 bundle=%@ disposition=%lu decision=%@ uniqueIdentity=%d retainedSession=%d exactRetained=%d exactExistingBackground=%d sceneFrame=%@ scene=%@ handle=%@ process=%@ workspaceLaunchRequired=%d directSceneFactoryAllowed=0",
          bundleIdentifier,
          (unsigned long)ownerDisposition,
          ownerDecision,
          uniqueIdentity,
          retainedSession != nil,
          exactRetainedBackgroundTask,
          exactExistingBackgroundTask,
          lifecycle[@"sceneFrame"] ?: @"",
          sceneToken,
          handleToken,
          clientProcessToken,
          requiresWorkspaceColdLaunch);

    if (requiresWorkspaceWarmActivation) {
        self.context.workspaceActivationStartedWithExistingScene = YES;
        [self.context.openTransaction advanceToState:
            MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease
                                    atDate:[NSDate date]];
        [self beginWorkspaceColdLaunchForBundleIdentifier:bundleIdentifier
                                               fromSource:source];
        return;
    }

    if (targetFullscreenOwner) {
        [self.context.openTransaction advanceToState:
            MFSmallWindowOpenTransactionStatePreparingPresenter
                                    atDate:[NSDate date]];
        [self continueOpeningBundleIdentifier:bundleIdentifier
                                   fromSource:source
                              exactSceneOnly:YES];
        [self beginHomeUnderlayDemotionForBundleIdentifier:bundleIdentifier
                                               fromSource:source];
        return;
    }
    [self.context.openTransaction advanceToState:
        MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease
                                atDate:[NSDate date]];
    self.context.workspaceActivationStartedWithExistingScene = NO;
    [self beginWorkspaceColdLaunchForBundleIdentifier:bundleIdentifier
                                           fromSource:source];
}

- (void)beginWorkspaceColdLaunchForBundleIdentifier:
        (NSString *)bundleIdentifier
                                         fromSource:
        (MFSmallWindowRequestSource)source {
    if (bundleIdentifier.length == 0 ||
        self.context.openTransaction.state !=
            MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease ||
        self.context.coordinator != nil ||
        self.context.surfaceLease.owner !=
            MFSmallWindowSurfaceOwnerNone ||
        self.context.surfaceLease.transferPhase !=
            MFSmallWindowSurfaceTransferPhaseIdle ||
        !MFSystemWorkspaceOpenContractAvailable()) {
        [self finishOpenTransactionWithFailureReason:
            @"workspace-cold-launch-precondition-rejected"];
        [self recordReportEvent:
            @"workspace-cold-launch-precondition-rejected"
                        details:@{
            @"bundleIdentifier": bundleIdentifier ?: @"",
            @"workspaceContract": @(
                MFSystemWorkspaceOpenContractAvailable()),
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer],
                self.context.surfaceLeaseBundleIdentifier)
        }
                       terminal:YES];
        return;
    }

    self.context.activeOpenUsesWorkspaceColdLaunch = YES;
    self.context.workspaceColdLaunchRequestSource = source;
    self.context.workspaceColdLaunchGeneration += 1;
    NSUInteger generation =
        self.context.workspaceColdLaunchGeneration;
    self.context.workspaceColdLaunchScheduleGeneration += 1;
    self.context.workspaceColdLaunchPollIndex = 0;
    self.context.workspaceColdLaunchStartedAt = [NSDate date];
    [self showStartupCoverForBundleIdentifier:bundleIdentifier
                            obscuresWorkspace:YES];
    if (self.context.startupCoverWindow == nil ||
        self.context.startupCoverWindow.hidden ||
        self.context.startupCoverWindow.alpha <= 0.01 ||
        !self.context.startupCoverObscuresWorkspace) {
        self.context.workspaceColdLaunchGeneration += 1;
        self.context.workspaceColdLaunchStartedAt = nil;
        self.context.activeOpenUsesWorkspaceColdLaunch = NO;
        [self finishOpenTransactionWithFailureReason:
            @"workspace-cold-launch-cover-unavailable"];
        [self recordReportEvent:
            @"workspace-cold-launch-cover-unavailable"
                        details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"normalSystemWorkspaceLaunchIssued": @NO,
            @"visibleWorkspaceBootstrapAllowed": @NO,
            @"directColdSceneFactoryFallback": @NO,
            @"representation":
                self.context.startupRepresentationMetadata ?: @{}
        }
                       terminal:YES];
        return;
    }
    [self recordReportEvent:@"workspace-cold-launch-started-v130"
                    details:@{
        @"bundleIdentifier": bundleIdentifier,
        @"source": MFSmallWindowRequestSourceName(source),
        @"underlayBundleIdentifier":
            self.context.activeRequestWorkspaceSourceBundleIdentifier ?: @"",
        @"normalSystemWorkspaceLaunch": @YES,
        @"activationMode":
            self.context.workspaceActivationStartedWithExistingScene ?
                @"warm-existing-scene-v167" : @"cold-new-scene",
        @"legacyBackgroundExactPresenterAllowed": @NO,
        @"directColdSceneFactoryUsed": @NO,
        @"workspacePrimaryIntermediateObscured": @(
            self.context.startupCoverObscuresWorkspace),
        @"createsSecondScene": @NO,
        @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
            [self.context surfaceLeasePointer],
            self.context.surfaceLeaseBundleIdentifier)
    }
                   terminal:NO];
    NSLog(@"[MeiFlow] small-window evidence stage=workspace-activation-started-v167 bundle=%@ source=%@ generation=%lu mode=%@ coverObscuresWorkspace=%d systemWorkspaceLaunch=1 directSceneFactory=0 legacyBackgroundExactPresenter=0",
          bundleIdentifier,
          MFSmallWindowRequestSourceName(source),
          (unsigned long)generation,
          self.context.workspaceActivationStartedWithExistingScene ?
              @"warm-existing-scene" : @"cold-new-scene",
          self.context.startupCoverObscuresWorkspace);

    __weak typeof(self) weakSelf = self;
    dispatch_async(self.context.workspaceOpenQueue, ^{
        @autoreleasepool {
            NSDate *startedAt = [NSDate date];
            BOOL issued = NO;
            NSException *caughtException = nil;
            @try {
                issued = MFOpenApplicationWithSystemWorkspace(
                    bundleIdentifier);
            } @catch (NSException *exception) {
                caughtException = exception;
            }
            NSTimeInterval duration = -startedAt.timeIntervalSinceNow;
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (self == nil ||
                    self.context.workspaceColdLaunchGeneration !=
                        generation ||
                    !self.context.activeOpenUsesWorkspaceColdLaunch) {
                    return;
                }
                [self recordReportEvent:
                    @"workspace-cold-launch-method-returned-v130"
                                details:@{
                    @"bundleIdentifier": bundleIdentifier,
                    @"issued": @(issued),
                    @"durationSeconds": @(duration),
                    @"methodReturnIsOwnerCompletion": @NO,
                    @"exceptionName": caughtException.name ?: @"",
                    @"exceptionReason": caughtException.reason ?: @""
                }
                               terminal:NO];
                NSLog(@"[MeiFlow] small-window evidence stage=workspace-activation-method-returned-v167 bundle=%@ mode=%@ issued=%d duration=%.3f exception=%@ ownerCompletion=0",
                      bundleIdentifier,
                      self.context.workspaceActivationStartedWithExistingScene ?
                          @"warm-existing-scene" : @"cold-new-scene",
                      issued,
                      duration,
                      caughtException.name ?: @"");
            });
        }
    });
    [self scheduleWorkspaceColdLaunchForBundleIdentifier:bundleIdentifier
                                              fromSource:source
                                              generation:generation
                                                   delay:0.0];
}

- (void)scheduleWorkspaceColdLaunchForBundleIdentifier:
        (NSString *)bundleIdentifier
                                         fromSource:
        (MFSmallWindowRequestSource)source
                                         generation:(NSUInteger)generation
                                              delay:(NSTimeInterval)delay {
    if (self.context.workspaceColdLaunchGeneration != generation ||
        !self.context.activeOpenUsesWorkspaceColdLaunch ||
        self.context.openTransaction.state !=
            MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease) {
        return;
    }
    self.context.workspaceColdLaunchScheduleGeneration += 1;
    NSUInteger scheduleGeneration =
        self.context.workspaceColdLaunchScheduleGeneration;
    NSTimeInterval boundedDelay = isfinite(delay) ?
        MIN(MAX(delay, 0.0), 0.5) : 0.5;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(boundedDelay * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (self.context.workspaceColdLaunchGeneration != generation ||
            self.context.workspaceColdLaunchScheduleGeneration !=
                scheduleGeneration ||
            !self.context.activeOpenUsesWorkspaceColdLaunch) {
            return;
        }
        NSUInteger pollIndex = self.context.workspaceColdLaunchPollIndex;
        self.context.workspaceColdLaunchPollIndex += 1;
        [self pollWorkspaceColdLaunchForBundleIdentifier:bundleIdentifier
                                              fromSource:source
                                              generation:generation
                                               pollIndex:pollIndex];
    });
}

- (void)pollWorkspaceColdLaunchForBundleIdentifier:
        (NSString *)bundleIdentifier
                                         fromSource:
        (MFSmallWindowRequestSource)source
                                         generation:(NSUInteger)generation
                                          pollIndex:(NSUInteger)pollIndex {
    if (self.context.workspaceColdLaunchGeneration != generation ||
        !self.context.activeOpenUsesWorkspaceColdLaunch ||
        self.context.openTransaction.state !=
            MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease ||
        self.context.coordinator != nil) {
        return;
    }

    id scene = nil;
    id handle = nil;
    id clientProcess = nil;
    NSDictionary<NSString *, id> *identity = nil;
    BOOL unique = MFResolveUniqueApplicationSceneIdentity(
        bundleIdentifier, &scene, &handle, &clientProcess, &identity);
    NSDictionary<NSString *, id> *lifecycle =
        MFApplicationSceneLifecycleSnapshot(scene);
    NSDictionary<NSString *, id> *bridge =
        [MFBridgeTransport latestForegroundStateDictionary] ?: @{};
    NSString *sceneIdentifier = [identity[@"sceneIdentifier"]
        isKindOfClass:NSString.class] ? identity[@"sceneIdentifier"] : @"";
    NSString *bridgeBundle = [bridge[@"bundleIdentifier"]
        isKindOfClass:NSString.class] ? bridge[@"bundleIdentifier"] : @"";
    NSString *bridgeScene = [bridge[@"sceneIdentifier"]
        isKindOfClass:NSString.class] ? bridge[@"sceneIdentifier"] : @"";
    NSDate *bridgeReceivedAt = [bridge[@"receivedAt"]
        isKindOfClass:NSDate.class] ? bridge[@"receivedAt"] : nil;
    BOOL bridgeBelongsToThisLaunch = bridgeReceivedAt != nil &&
        self.context.workspaceColdLaunchStartedAt != nil &&
        [bridgeReceivedAt compare:self.context.workspaceColdLaunchStartedAt] !=
            NSOrderedAscending;
    NSInteger currentOrientation = UIInterfaceOrientationUnknown;
    MFResolveMainDisplayInterfaceOrientation(&currentOrientation, NULL);
    NSDictionary<NSString *, id> *orientationPolicy =
        MFSmallWindowInstalledOrientationPolicy(
            bundleIdentifier, currentOrientation);
    MFSmallWindowOrientationAspect requiredAspect =
        (MFSmallWindowOrientationAspect)[
            orientationPolicy[@"aspectValue"] integerValue];
    MFSmallWindowOrientationSize bridgeSize = {
        [bridge[@"width"] doubleValue],
        [bridge[@"height"] doubleValue]
    };
    BOOL boundsMatch = ![orientationPolicy[@"constrained"] boolValue] ||
        MFSmallWindowOrientationAspectMatchesSize(
            requiredAspect, bridgeSize);
    BOOL exactBridge = bridgeBelongsToThisLaunch &&
        [bridge[@"active"] boolValue] &&
        [bridgeBundle isEqualToString:bundleIdentifier] &&
        sceneIdentifier.length > 0 &&
        [bridgeScene isEqualToString:sceneIdentifier];
    NSString *frontmost = MFFrontmostApplicationBundleIdentifier();
    BOOL workspacePrimary = [frontmost isEqualToString:bundleIdentifier];
    BOOL lifecycleReady = [lifecycle[@"evidenceComplete"] boolValue] &&
        [lifecycle[@"foreground"] boolValue] &&
        ![lifecycle[@"backgrounded"] boolValue] &&
        [lifecycle[@"contentState"] integerValue] == 2 &&
        [lifecycle[@"processRunning"] boolValue] &&
        [lifecycle[@"processForeground"] boolValue] &&
        [lifecycle[@"processVisibility"] integerValue] == 2;
    BOOL ready = unique && workspacePrimary && lifecycleReady &&
        exactBridge && boundsMatch;
    NSTimeInterval elapsed =
        self.context.workspaceColdLaunchStartedAt == nil ? 0.0 :
            -self.context.workspaceColdLaunchStartedAt.timeIntervalSinceNow;
    NSDictionary<NSString *, id> *sample = @{
        @"pollIndex": @(pollIndex),
        @"elapsedSeconds": @(MAX(0.0, elapsed)),
        @"identity": identity ?: @{},
        @"lifecycle": lifecycle ?: @{},
        @"frontmostBundleIdentifier": frontmost ?: @"",
        @"workspacePrimary": @(workspacePrimary),
        @"bridgeBelongsToThisLaunch": @(bridgeBelongsToThisLaunch),
        @"exactBridge": @(exactBridge),
        @"boundsMatch": @(boundsMatch),
        @"bridgeBounds": NSStringFromCGSize(CGSizeMake(
            bridgeSize.width, bridgeSize.height)),
        @"targetOrientationPolicy": orientationPolicy ?: @{},
        @"ready": @(ready)
    };
    if (pollIndex == 0 || pollIndex % 20 == 0 || ready) {
        [self recordReportEvent:
            @"workspace-cold-launch-observation-v130"
                        details:sample
                       terminal:NO];
    }

    if (ready) {
        NSString *sceneToken = MFSmallWindowObjectToken(scene);
        NSString *handleToken = MFSmallWindowObjectToken(handle);
        NSString *processToken = MFSmallWindowObjectToken(clientProcess);
        BOOL identityAlreadyBound =
            [self.context.openTransaction.expectedSceneIdentifier
                isEqualToString:sceneIdentifier] &&
            [self.context.openTransaction.expectedSceneToken
                isEqualToString:sceneToken] &&
            [self.context.openTransaction.expectedHandleToken
                isEqualToString:handleToken] &&
            [self.context.openTransaction.expectedClientProcessToken
                isEqualToString:processToken];
        BOOL identityBound = identityAlreadyBound ||
            [self.context.openTransaction
                bindExpectedSceneIdentifier:sceneIdentifier
                                  sceneToken:sceneToken
                                 handleToken:handleToken
                          clientProcessToken:processToken];
        MFSmallWindowUnderlayPolicy underlayPolicy =
            self.context.activeRequestWorkspaceSourceBundleIdentifier.length >
                    0 ?
                MFSmallWindowUnderlayPolicyPreserveCurrentApp :
                MFSmallWindowUnderlayPolicyHome;
        self.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
            MFSmallWindowSurfaceOwnerWorkspaceFull, underlayPolicy);
        self.context.surfaceLeaseGeneration += 1;
        BOOL leasePrepared = MFSmallWindowSurfaceLeaseBeginTransfer(
            [self.context surfaceLeasePointer],
            MFSmallWindowSurfaceOwnerMeiFlowFloating,
            underlayPolicy,
            self.context.surfaceLeaseGeneration);
        if (!identityBound || !leasePrepared) {
            self.context.workspaceColdLaunchGeneration += 1;
            self.context.workspaceColdLaunchStartedAt = nil;
            [self finishOpenTransactionWithFailureReason:
                @"workspace-cold-launch-owner-bind-rejected"];
            [self requestWorkspaceReleaseUnderlayForBundleIdentifier:
                    bundleIdentifier
                                                       completion:
                ^(BOOL issued, NSDictionary<NSString *, id> *underlay) {
                self.context.activeOpenUsesWorkspaceColdLaunch = NO;
                self.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
                    MFSmallWindowSurfaceOwnerNone,
                    MFSmallWindowUnderlayPolicyHome);
                [self hideStartupCover];
                [self recordReportEvent:
                    @"workspace-cold-launch-owner-bind-rejected"
                                details:@{
                    @"sample": sample,
                    @"identityBound": @(identityBound),
                    @"identityAlreadyBound": @(identityAlreadyBound),
                    @"leasePrepared": @(leasePrepared),
                    @"underlayRestoreIssued": @(issued),
                    @"underlayRestore": underlay ?: @{},
                    @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                        [self.context surfaceLeasePointer],
                        self.context.surfaceLeaseBundleIdentifier)
                }
                               terminal:YES];
            }];
            return;
        }
        self.context.expectedDemotionScene = scene;
        self.context.expectedDemotionHandle = handle;
        self.context.expectedDemotionClientProcess = clientProcess;
        self.context.workspaceColdLaunchStartedAt = nil;
        self.context.workspaceColdLaunchScheduleGeneration += 1;
        [self recordReportEvent:@"workspace-cold-scene-ready-v130"
                        details:@{
            @"sample": sample,
            @"sceneToken": sceneToken,
            @"handleToken": handleToken,
            @"processToken": processToken,
            @"sameSceneWillTransferToFloating": @YES,
            @"identityAlreadyBound": @(identityAlreadyBound),
            @"createsSecondScene": @NO,
            @"activationMode":
                self.context.workspaceActivationStartedWithExistingScene ?
                    @"warm-existing-scene-v167" : @"cold-new-scene",
            @"legacyBackgroundExactPresenterAllowed": @NO,
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer],
                self.context.surfaceLeaseBundleIdentifier)
        }
                       terminal:NO];
        NSLog(@"[MeiFlow] small-window evidence stage=workspace-activation-scene-ready-v167 bundle=%@ mode=%@ scene=%@ sceneToken=%@ handleToken=%@ processToken=%@ elapsed=%.3f bridgeBounds=%@ boundsMatch=%d sameSceneWillTransfer=1 createsSecondScene=0 legacyBackgroundExactPresenter=0",
              bundleIdentifier,
              self.context.workspaceActivationStartedWithExistingScene ?
                  @"warm-existing-scene" : @"cold-new-scene",
              sceneIdentifier,
              sceneToken,
              handleToken,
              processToken,
              elapsed,
              sample[@"bridgeBounds"] ?: @"",
              boundsMatch);
        self.context.activeOpenUsesSceneSurfaceHandoff = YES;
        [self.context.openTransaction advanceToState:
            MFSmallWindowOpenTransactionStatePreparingPresenter
                                    atDate:[NSDate date]];
        [self continueOpeningBundleIdentifier:bundleIdentifier
                                   fromSource:source
                              exactSceneOnly:YES];
        [self recordReportEvent:@"workspace-cold-handoff-armed-v166"
                        details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"sceneToken": sceneToken,
            @"handleToken": handleToken,
            @"processToken": processToken,
            @"coordinatorCreated": @(self.context.coordinator != nil),
            @"homeRequestIssued": @NO,
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer],
                self.context.surfaceLeaseBundleIdentifier),
            @"legacyExactPresenterAllowed": @NO
        }
                       terminal:NO];
        NSLog(@"[MeiFlow] small-window handoff stage=workspace-cold-armed-v166 bundle=%@ scene=%@ handle=%@ process=%@ coordinatorCreated=%d homeRequestIssued=0 legacyFallback=0",
              bundleIdentifier,
              sceneToken,
              handleToken,
              processToken,
              self.context.coordinator != nil);
        [self beginHomeUnderlayDemotionForBundleIdentifier:bundleIdentifier
                                               fromSource:source];
        return;
    }

    if (elapsed >= MFWorkspaceColdLaunchMaximumDuration) {
        self.context.workspaceColdLaunchGeneration += 1;
        self.context.workspaceColdLaunchStartedAt = nil;
        [self finishOpenTransactionWithFailureReason:
            @"workspace-cold-launch-timeout"];
        [self requestWorkspaceReleaseUnderlayForBundleIdentifier:
                bundleIdentifier
                                                   completion:
            ^(BOOL issued, NSDictionary<NSString *, id> *details) {
            self.context.activeOpenUsesWorkspaceColdLaunch = NO;
            [self hideStartupCover];
            [self recordReportEvent:@"workspace-cold-launch-timeout"
                            details:@{
                @"lastSample": sample,
                @"timeoutSeconds": @(
                    MFWorkspaceColdLaunchMaximumDuration),
                @"underlayRestoreIssued": @(issued),
                @"underlayRestore": details ?: @{},
                @"floatingPresenterCreated": @NO,
                @"directColdSceneFactoryFallback": @NO
            }
                           terminal:YES];
        }];
        return;
    }
    NSTimeInterval watchdogDelay = elapsed < 2.0 ?
        MFWorkspaceColdLaunchPollInterval : 0.25;
    [self scheduleWorkspaceColdLaunchForBundleIdentifier:bundleIdentifier
                                              fromSource:source
                                              generation:generation
                                                   delay:watchdogDelay];
}

- (void)requestWorkspaceReleaseUnderlayForBundleIdentifier:
        (NSString *)bundleIdentifier
                                               completion:
        (void (^)(BOOL issued,
                  NSDictionary<NSString *, id> *details))completion {
    NSString *underlayBundleIdentifier =
        self.context.activeRequestWorkspaceSourceBundleIdentifier ?: @"";
    BOOL restoreApplication =
        self.context.activeOpenUsesWorkspaceColdLaunch &&
        underlayBundleIdentifier.length > 0 &&
        ![underlayBundleIdentifier isEqualToString:bundleIdentifier] &&
        ![underlayBundleIdentifier isEqualToString:@"com.apple.springboard"];
    if (!restoreApplication) {
        NSDictionary<NSString *, id> *homeDetails = nil;
        BOOL issued = MFReturnToHomeScreenWithCompletion(nil, &homeDetails);
        if (completion != nil) {
            completion(issued, @{
                @"route": @"home",
                @"underlayBundleIdentifier": underlayBundleIdentifier,
                @"details": homeDetails ?: @{}
            });
        }
        return;
    }

    dispatch_async(self.context.workspaceOpenQueue, ^{
        BOOL issued = MFOpenApplicationWithSystemWorkspace(
            underlayBundleIdentifier);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion != nil) {
                completion(issued, @{
                    @"route": @"application",
                    @"underlayBundleIdentifier": underlayBundleIdentifier,
                    @"methodReturnIsOwnerCompletion": @NO
                });
            }
        });
    });
}

- (void)beginHomeUnderlayDemotionForBundleIdentifier:
        (NSString *)bundleIdentifier
                                          fromSource:
        (MFSmallWindowRequestSource)source {
    id scene = nil;
    id handle = nil;
    id clientProcess = nil;
    NSDictionary<NSString *, id> *identity = nil;
    BOOL identityComplete = MFResolveUniqueApplicationSceneIdentity(
        bundleIdentifier,
        &scene,
        &handle,
        &clientProcess,
        &identity
    );
    if (!identityComplete) {
        MFSmallWindowSurfaceLeaseCancelTransfer(
            [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        [self finishOpenTransactionWithFailureReason:
            @"fullscreen-to-small-identity-rejected"];
        if (self.context.activeOpenUsesWorkspaceColdLaunch) {
            [self requestWorkspaceReleaseUnderlayForBundleIdentifier:
                    bundleIdentifier
                                                       completion:
                ^(BOOL issued, NSDictionary<NSString *, id> *underlay) {
                self.context.activeOpenUsesWorkspaceColdLaunch = NO;
                [self hideStartupCover];
                [self recordReportEvent:
                    @"fullscreen-to-small-identity-rejected"
                                details:@{
                    @"identity": identity ?: @{},
                    @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                        [self.context surfaceLeasePointer],
                        self.context.surfaceLeaseBundleIdentifier),
                    @"homeRequestIssued": @(issued),
                    @"workspaceColdLaunch": @YES,
                    @"underlayRestore": underlay ?: @{}
                }
                               terminal:YES];
            }];
            return;
        }
        [self recordReportEvent:@"fullscreen-to-small-identity-rejected"
                        details:@{
            @"identity": identity ?: @{},
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
            @"homeRequestIssued": @NO
        }
                       terminal:YES];
        return;
    }
    self.context.expectedDemotionScene = scene;
    self.context.expectedDemotionHandle = handle;
    self.context.expectedDemotionClientProcess = clientProcess;
    self.context.homeUnderlayGeneration += 1;
    NSUInteger generation = self.context.homeUnderlayGeneration;
    [self recordReportEvent:@"fullscreen-to-small-home-underlay-prepared"
                    details:@{
        @"identity": identity ?: @{},
        @"lifecycleBeforeHome":
            MFApplicationSceneLifecycleSnapshot(scene),
        @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
            [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
        @"homeIsOwnerEvidence": @NO,
        @"coldCreateAllowed": @NO,
        @"processLaunchAllowed": @NO,
        @"updateSceneTransactionAllowed": @NO
    }
                   terminal:NO];

    __weak typeof(self) weakSelf = self;
    [self requestWorkspaceReleaseUnderlayForBundleIdentifier:
            bundleIdentifier
                                               completion:
        ^(BOOL issued, NSDictionary<NSString *, id> *underlayDetails) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self.context.homeUnderlayGeneration != generation) {
            return;
        }
        if (issued) {
            [self recordReportEvent:@"home-underlay-request-issued"
                            details:@{
                @"underlay": underlayDetails ?: @{},
                @"homeIsOwnerEvidence": @NO,
                @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                    [self.context surfaceLeasePointer],
                    self.context.surfaceLeaseBundleIdentifier)
            }
                           terminal:NO];
            [self pollHomeUnderlayDemotionForBundleIdentifier:
                    bundleIdentifier
                                                  fromSource:source
                                                  generation:generation
                                                   pollIndex:0
                                          consecutiveSamples:0];
            return;
        }
        MFSmallWindowSurfaceLeaseCancelTransfer(
            [self.context surfaceLeasePointer],
            self.context.surfaceLease.generation);
        self.context.homeUnderlayGeneration += 1;
        self.context.expectedDemotionScene = nil;
        self.context.expectedDemotionHandle = nil;
        self.context.expectedDemotionClientProcess = nil;
        self.context.activeOpenUsesWorkspaceColdLaunch = NO;
        [self hideStartupCover];
        [self finishOpenTransactionWithFailureReason:
            @"home-underlay-request-rejected"];
        [self recordReportEvent:@"home-underlay-request-rejected"
                        details:@{
            @"underlay": underlayDetails ?: @{},
            @"homeIsOwnerEvidence": @NO,
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer],
                self.context.surfaceLeaseBundleIdentifier)
        }
                       terminal:YES];
    }];
}

- (void)pollHomeUnderlayDemotionForBundleIdentifier:
        (NSString *)bundleIdentifier
                                          fromSource:
        (MFSmallWindowRequestSource)source
                                          generation:(NSUInteger)generation
                                           pollIndex:(NSUInteger)pollIndex
                                  consecutiveSamples:
        (NSUInteger)consecutiveSamples {
    BOOL makeBeforeBreak =
        self.context.activeOpenUsesSceneSurfaceHandoff;
    BOOL transferCanObserveRelease = makeBeforeBreak ?
        (self.context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhasePrepared ||
         self.context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseTargetAcquired) :
        self.context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhasePrepared;
    if (self.context.homeUnderlayGeneration != generation ||
        !transferCanObserveRelease) {
        return;
    }
    id scene = nil;
    id handle = nil;
    id clientProcess = nil;
    NSDictionary<NSString *, id> *identity = nil;
    BOOL unique = MFResolveUniqueApplicationSceneIdentity(
        bundleIdentifier,
        &scene,
        &handle,
        &clientProcess,
        &identity
    );
    NSDictionary<NSString *, id> *lifecycle =
        MFApplicationSceneLifecycleSnapshot(scene);
    NSString *frontmost = MFFrontmostApplicationBundleIdentifier();
    BOOL exactIdentity = unique && scene == self.context.expectedDemotionScene &&
        handle == self.context.expectedDemotionHandle &&
        clientProcess == self.context.expectedDemotionClientProcess;
    BOOL frontmostReleased = ![frontmost isEqualToString:bundleIdentifier];
    id<MFHostedSceneSession> activeSession =
        self.context.coordinator.activeSession;
    BOOL exactHandoffSourceReleaseObserved = makeBeforeBreak &&
        [activeSession respondsToSelector:
            @selector(sourceOwnerReleaseObserved)] &&
        activeSession.sourceOwnerReleaseObserved;
    BOOL sourceReleaseAuthority = makeBeforeBreak ?
        exactHandoffSourceReleaseObserved :
        [lifecycle[@"workspaceFullReleased"] boolValue];
    BOOL releaseCandidate = exactIdentity && frontmostReleased &&
        sourceReleaseAuthority &&
        (!makeBeforeBreak ||
         self.context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseTargetAcquired);
    NSUInteger nextConsecutiveSamples = releaseCandidate ?
        consecutiveSamples + 1 : 0;
    NSDictionary<NSString *, id> *sample = @{
        @"pollIndex": @(pollIndex),
        @"identity": identity ?: @{},
        @"lifecycle": lifecycle ?: @{},
        @"frontmostBundleIdentifier": frontmost ?: @"",
        @"exactIdentity": @(exactIdentity),
        @"frontmostReleased": @(frontmostReleased),
        @"sourceReleaseAuthority": @(sourceReleaseAuthority),
        @"sourceReleaseAuthorityRoute": makeBeforeBreak ?
            @"exact-handoff-owner-setter" :
            @"workspace-full-lifecycle",
        @"exactHandoffSourceReleaseObserved": @(
            exactHandoffSourceReleaseObserved),
        @"releaseCandidate": @(releaseCandidate),
        @"consecutiveSamples": @(nextConsecutiveSamples),
        @"homeCompletionIsOwnerEvidence": @NO
    };
    if (pollIndex == 0 || pollIndex % 10 == 0 || releaseCandidate) {
        [self recordReportEvent:@"home-underlay-owner-release-observation"
                        details:sample
                       terminal:NO];
    }
    if (nextConsecutiveSamples >= 2) {
        BOOL released = MFSmallWindowSurfaceLeaseReleaseSource(
            [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        if (!released) {
            [self finishOpenTransactionWithFailureReason:
                @"surface-owner-release-rejected"];
            [self recordReportEvent:@"surface-owner-release-rejected"
                            details:@{
                @"sample": sample,
                @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                    [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier)
            }
                           terminal:YES];
            return;
        }
        self.context.activeRequestWorkspaceSourceBundleIdentifier = frontmost ?: @"";
        if (self.context.activeOpenUsesWorkspaceColdLaunch) {
            [self releaseWorkspaceBootstrapUnderlayCover];
        }
        [self recordReportEvent:@"workspace-full-owner-released-for-floating"
                        details:@{
            @"sample": sample,
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
            @"underlay": frontmost.length > 0 ? frontmost : @"home",
            @"workspaceColdLaunch": @(
                self.context.activeOpenUsesWorkspaceColdLaunch),
            @"sameTaskRequired": @YES
        }
                       terminal:NO];
        NSLog(@"[MeiFlow] small-window evidence stage=workspace-owner-released-v131 bundle=%@ scene=%@ sceneToken=%@ handleToken=%@ processToken=%@ frontmost=%@ workspaceColdLaunch=%d exactIdentity=%d consecutiveSamples=%lu",
              bundleIdentifier,
              [identity[@"sceneIdentifier"]
                  isKindOfClass:NSString.class] ?
                  identity[@"sceneIdentifier"] : @"",
              MFSmallWindowObjectToken(scene),
              MFSmallWindowObjectToken(handle),
              MFSmallWindowObjectToken(clientProcess),
              frontmost ?: @"",
              self.context.activeOpenUsesWorkspaceColdLaunch,
              exactIdentity,
              (unsigned long)nextConsecutiveSamples);
        if (!makeBeforeBreak) {
            [self.context.openTransaction advanceToState:
                MFSmallWindowOpenTransactionStatePreparingPresenter
                                        atDate:[NSDate date]];
            [self continueOpeningBundleIdentifier:bundleIdentifier
                                       fromSource:source
                                  exactSceneOnly:YES];
        }
        return;
    }
    if (pollIndex + 1 >= 100) {
        // Legacy paths had no owner-setter signal and retain their old
        // fail-closed normalization. A make-before-break path must never fake
        // ReleaseSource when its exact Handoff did not observe that event.
        if (!makeBeforeBreak) {
            MFSmallWindowSurfaceLeaseReleaseSource(
                [self.context surfaceLeasePointer],
                self.context.surfaceLease.generation);
        }
        MFSmallWindowSurfaceLeaseCancelTransfer(
            [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        self.context.homeUnderlayGeneration += 1;
        [self finishOpenTransactionWithFailureReason:
            @"home-underlay-owner-release-timeout"];
        self.context.expectedDemotionScene = nil;
        self.context.expectedDemotionHandle = nil;
        self.context.expectedDemotionClientProcess = nil;
        if (self.context.activeOpenUsesWorkspaceColdLaunch) {
            [self requestWorkspaceReleaseUnderlayForBundleIdentifier:
                    bundleIdentifier
                                                       completion:
                ^(BOOL issued, NSDictionary<NSString *, id> *underlay) {
                self.context.activeOpenUsesWorkspaceColdLaunch = NO;
                [self hideStartupCover];
                [self recordReportEvent:
                    @"home-underlay-owner-release-timeout"
                                details:@{
                    @"timeoutSeconds": @5.0,
                    @"lastSample": sample,
                    @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                        [self.context surfaceLeasePointer],
                        self.context.surfaceLeaseBundleIdentifier),
                    @"floatingPresenterCreated": @NO,
                    @"workspaceColdLaunch": @YES,
                    @"underlayRestoreIssued": @(issued),
                    @"underlayRestore": underlay ?: @{}
                }
                               terminal:YES];
            }];
            return;
        }
        [self restoreFullscreenAfterFloatingOpenFailureForBundleIdentifier:
            bundleIdentifier
                                                               reason:
            @"home-underlay-owner-release-timeout"
                                                           completion:
            ^(NSDictionary<NSString *,id> *result) {
            [self recordReportEvent:@"home-underlay-owner-release-timeout"
                            details:@{
                @"timeoutSeconds": @5.0,
                @"lastSample": sample,
                @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                    [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
                @"floatingPresenterCreated": @NO,
                @"rollbackFullscreen": result ?: @{}
            }
                           terminal:YES];
        }];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(0.05 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self pollHomeUnderlayDemotionForBundleIdentifier:bundleIdentifier
                                              fromSource:source
                                              generation:generation
                                               pollIndex:pollIndex + 1
                                      consecutiveSamples:nextConsecutiveSamples];
    });
}

- (void)continueOpeningBundleIdentifier:(NSString *)bundleIdentifier
                              fromSource:(MFSmallWindowRequestSource)source
                         exactSceneOnly:(BOOL)exactSceneOnly {
    // Latch the owner-preservation policy before any precondition can fail.
    // Otherwise an exact WorkspaceFull -> floating attempt rejected at this
    // first gate would incorrectly fall into the cold/destructive abort path.
    self.context.activeOpenUsesExactExistingScene = exactSceneOnly;
    BOOL transitionHandoffPrepared =
        self.context.activeOpenUsesSceneSurfaceHandoff &&
        self.context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhasePrepared;
    if (bundleIdentifier.length == 0 || self.context.coordinator != nil ||
        self.context.openTransaction.state !=
            MFSmallWindowOpenTransactionStatePreparingPresenter ||
        !transitionHandoffPrepared ||
        self.context.surfaceLease.targetOwner !=
            MFSmallWindowSurfaceOwnerMeiFlowFloating) {
        NSDictionary<NSString *, id> *failureDetails = @{
            @"bundleIdentifier": bundleIdentifier ?: @"",
            @"exactSceneOnly": @(exactSceneOnly),
            @"openTransaction": [self.context.openTransaction
                diagnosticSnapshotAtDate:[NSDate date]],
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier)
        };
        [self finishOpenTransactionWithFailureReason:
            @"floating-open-precondition-failed"];
        [self abortFloatingOpenForCoordinator:self.context.coordinator
                             bundleIdentifier:bundleIdentifier ?: @""
                                        reason:
            @"floating-open-precondition-failed"
                                       details:failureDetails
                             restoreFullscreen:
            self.context.activeRequestStartedFromTargetFullscreen];
        return;
    }
    self.context.workspaceRouteReacquiredDuringFloatingOpen = NO;
    if (exactSceneOnly &&
        !self.context.activeOpenUsesWorkspaceColdLaunch) {
        [self hideStartupCover];
        self.context.startupRepresentationMetadata = @{
            @"available": @NO,
            @"route": @"not-used-for-exact-hot-scene-transfer",
            @"reason": @"same-running-app-must-not-show-cold-launch-screen"
        };
        [self recordReportEvent:@"startup-representation-skipped-for-hot-transfer"
                        details:@{
            @"representation": self.context.startupRepresentationMetadata,
            @"homeRemainsVisibleUntilFirstClientLayer": @YES
        }
                       terminal:NO];
    } else if (!exactSceneOnly) {
        [self showStartupCoverForBundleIdentifier:bundleIdentifier
                                obscuresWorkspace:NO];
        [self recordReportEvent:(self.context.startupCoverWindow == nil ?
             @"startup-representation-unavailable" :
             @"startup-representation-shown")
                        details:@{
            @"representation": self.context.startupRepresentationMetadata ?: @{}
        }
                       terminal:NO];
    } else {
        NSMutableDictionary<NSString *, id> *metadata =
            [self.context.startupRepresentationMetadata mutableCopy] ?:
                [NSMutableDictionary dictionary];
        metadata[@"route"] =
            @"workspace-cold-launch-to-exact-floating";
        metadata[@"sameSceneOwnerTransfer"] = @YES;
        metadata[@"heldUntilFloatingFirstLayer"] = @YES;
        self.context.startupRepresentationMetadata = [metadata copy];
        [self recordReportEvent:
            @"startup-representation-retained-for-owner-transfer-v130"
                        details:@{
            @"representation": self.context.startupRepresentationMetadata,
            @"workspacePrimaryObscured": @(
                self.context.startupCoverObscuresWorkspace)
        }
                       terminal:NO];
    }

    MFFlymeWindowShellPresenter *presenter = [MFFlymeWindowShellPresenter new];
    [presenter setSystemSwitcherVisuallyOccluded:
        self.router.switcherVisualOcclusionActive
                                          reason:@"presenter-created"];
    presenter.defersInitialRevealUntilClientLayer = YES;
    id<MFSceneSessionProviding> openingProvider =
        [[MFSceneSurfaceHandoffSessionProvider alloc]
            initWithExpectedScene:self.context.expectedDemotionScene
                    expectedHandle:self.context.expectedDemotionHandle
             expectedClientProcess:
                self.context.expectedDemotionClientProcess];
    MFSmallWindowCoordinator *coordinator = [[MFSmallWindowCoordinator alloc]
        initWithSessionProvider:openingProvider presenter:presenter];
    self.context.presenter = presenter;
    self.context.coordinator = coordinator;
    self.context.activeHostRevealed = NO;
    self.context.nativeOrientationPresenterRefreshAttempted = NO;
    self.context.nativeOrientationPresenterRefreshInFlight = NO;
    self.context.nativeOrientationPresenterRefreshSucceeded = NO;
    self.context.nativeOrientationInitialLayerSignature = @"";
    self.context.nativeOrientationReplacementLayerSignature = @"";
    self.context.nativeSurfaceEvidenceSignature = @"";
    // The launcher is a system-global entry and remains available while a
    // stable floating session exists. Backend owner transitions never suppress
    // Launcher App-intent capture; the root router queues the latest selection.
    [self.launcherController setHiddenForActiveWindow:NO];

    MFSmallWindowSessionContext *callbackContext = self.context;
    callbackContext.callbackGeneration += 1;
    NSUInteger callbackGeneration = callbackContext.callbackGeneration;
    MFSmallWindowSessionRecord *callbackRecord =
        [self.router.sessionRegistry recordForBundleIdentifier:
            callbackContext.bundleIdentifier];
    if (callbackRecord.sessionContext == callbackContext) {
        callbackRecord.operationGeneration = callbackGeneration;
    }
    __weak typeof(self) weakSelf = self;
    __weak MFSmallWindowSessionContext *weakCallbackContext = callbackContext;
    __weak MFSmallWindowCoordinator *weakCallbackCoordinator = coordinator;
    presenter.minimizeRequestHandler = ^{
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowSessionContext *context = weakCallbackContext;
        MFSmallWindowCoordinator *callbackCoordinator = weakCallbackCoordinator;
        if ([self validateCallbackContext:context
                               generation:callbackGeneration
                              coordinator:callbackCoordinator]) {
            [self minimizeActiveWindow];
        }
    };
    presenter.restoreRequestHandler = ^{
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowSessionContext *context = weakCallbackContext;
        MFSmallWindowCoordinator *callbackCoordinator = weakCallbackCoordinator;
        if ([self validateCallbackContext:context
                               generation:callbackGeneration
                              coordinator:callbackCoordinator]) {
            [self.router openBundleIdentifier:context.bundleIdentifier
                                   fromSource:callbackCoordinator.activeRequest.source];
        }
    };
    presenter.restoreMinimizedRequestHandler = ^{
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowSessionContext *context = weakCallbackContext;
        MFSmallWindowCoordinator *callbackCoordinator = weakCallbackCoordinator;
        if ([self validateCallbackContext:context
                               generation:callbackGeneration
                              coordinator:callbackCoordinator]) {
            [self restoreMinimizedActiveWindow];
        }
    };
    presenter.hideAtEdgeRequestHandler = ^{
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowSessionContext *context = weakCallbackContext;
        MFSmallWindowCoordinator *callbackCoordinator = weakCallbackCoordinator;
        if ([self validateCallbackContext:context
                               generation:callbackGeneration
                              coordinator:callbackCoordinator]) {
            [self hideActiveWindowAtEdge];
        }
    };
    presenter.fullscreenRequestHandler = ^{
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowSessionContext *context = weakCallbackContext;
        MFSmallWindowCoordinator *callbackCoordinator = weakCallbackCoordinator;
        if ([self validateCallbackContext:context
                               generation:callbackGeneration
                              coordinator:callbackCoordinator]) {
            [self enterFullscreen];
        }
    };
    presenter.closeRequestHandler = ^{
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowSessionContext *context = weakCallbackContext;
        MFSmallWindowCoordinator *callbackCoordinator = weakCallbackCoordinator;
        if ([self validateCallbackContext:context
                               generation:callbackGeneration
                              coordinator:callbackCoordinator]) {
            [self.router requestCloseWorker:self reason:@"manual-control"];
        }
    };
    presenter.keyboardDismissRequestHandler = ^{
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowSessionContext *context = weakCallbackContext;
        MFSmallWindowCoordinator *callbackCoordinator =
            weakCallbackCoordinator;
        if ([self validateCallbackContext:context
                               generation:callbackGeneration
                              coordinator:callbackCoordinator]) {
            [MFBridgeTransport requestKeyboardDismissalForActiveTarget];
        }
    };
    presenter.interactionEventHandler = ^(
        NSString *event,
        NSDictionary<NSString *, id> *details
    ) {
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowSessionContext *context = weakCallbackContext;
        MFSmallWindowCoordinator *callbackCoordinator = weakCallbackCoordinator;
        if ([self validateCallbackContext:context
                               generation:callbackGeneration
                              coordinator:callbackCoordinator]) {
            [self recordReportEvent:event details:details terminal:NO];
        }
    };
    presenter.quickSessionDockVisibilityHandler = ^(BOOL visible) {
        __strong typeof(weakSelf) self = weakSelf;
        [self.launcherController
            setLandscapeQuickSessionDockVisible:visible];
    };

    MFSmallWindowRequest *request = [[MFSmallWindowRequest alloc]
        initWithRequestIdentifier:NSUUID.UUID.UUIDString
                 bundleIdentifier:bundleIdentifier
           conversationIdentifier:
            self.context.pendingNotificationConversationIdentifier
                           source:source
                        createdAt:[NSDate date]];
    [coordinator openRequest:request completion:^(UIView *hostView,
                                                  NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowSessionContext *context = weakCallbackContext;
        MFSmallWindowCoordinator *callbackCoordinator = weakCallbackCoordinator;
        if (![self validateCallbackContext:context
                                generation:callbackGeneration
                               coordinator:callbackCoordinator]) {
            return;
        }
        if (error != nil || hostView == nil) {
            [self hideStartupCover];
            NSLog(@"[MeiFlow] small-window stage=open-failed source=%@ error=%@",
                  MFSmallWindowRequestSourceName(source),
                  error);
            NSMutableDictionary<NSString *, id> *details = [@{
                @"error": error.localizedDescription ?: @"",
                @"source": MFSmallWindowRequestSourceName(source)
            } mutableCopy];
            [details addEntriesFromDictionary:
                MFSmallWindowErrorDiagnostics(error)];
            [self abortFloatingOpenForCoordinator:callbackCoordinator
                                 bundleIdentifier:bundleIdentifier
                                            reason:@"scene-session-open-failed"
                                           details:[details copy]
                                 restoreFullscreen:
                context.activeRequestStartedFromTargetFullscreen];
            return;
        }
        NSLog(@"[MeiFlow] small-window stage=host-staged source=%@ host=%@",
              MFSmallWindowRequestSourceName(source),
              NSStringFromClass(hostView.class));
        if (context.activeOpenUsesSceneSurfaceHandoff &&
            context.surfaceLease.transferPhase ==
                MFSmallWindowSurfaceTransferPhasePrepared) {
            BOOL targetAcquired = MFSmallWindowSurfaceLeaseAcquireTarget(
                [context surfaceLeasePointer],
                context.surfaceLease.generation);
            [self recordReportEvent:
                targetAcquired ? @"floating-target-acquired-before-source-release" :
                    @"floating-target-acquire-rejected"
                            details:@{
                @"bundleIdentifier": bundleIdentifier,
                @"targetAcquired": @(targetAcquired),
                @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                    [context surfaceLeasePointer],
                    context.surfaceLeaseBundleIdentifier),
                @"makeBeforeBreak": @YES
            }
                           terminal:NO];
            if (!targetAcquired) {
                [self abortFloatingOpenForCoordinator:callbackCoordinator
                                     bundleIdentifier:bundleIdentifier
                                                reason:
                    @"floating-target-acquire-rejected"
                                               details:@{
                    @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                        [context surfaceLeasePointer],
                        context.surfaceLeaseBundleIdentifier)
                }
                                     restoreFullscreen:YES];
                return;
            }
        }
        NSDictionary<NSString *, id> *initialGeometryDiagnostics = nil;
        NSError *initialGeometryError = nil;
        if (![context.presenter
                reconcileStagedHostGeometryForRequest:
                    callbackCoordinator.activeRequest
                                         diagnostics:
                    &initialGeometryDiagnostics
                                               error:&initialGeometryError]) {
            [self abortFloatingOpenForCoordinator:callbackCoordinator
                                 bundleIdentifier:bundleIdentifier
                                            reason:
                @"initial-host-geometry-reconciliation-failed"
                                           details:@{
                @"error": initialGeometryError.localizedDescription ?: @"",
                @"geometry": initialGeometryDiagnostics ?: @{}
            }
                                 restoreFullscreen:
            context.activeRequestStartedFromTargetFullscreen];
            return;
        }
        [self recordReportEvent:@"initial-host-geometry-reconciled"
                        details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"geometry": initialGeometryDiagnostics ?: @{}
        }
                       terminal:NO];
        if (context.pendingInitialPresentation ==
                MFSmallWindowInitialPresentationMini) {
            BOOL anchorLeft = context.pendingMiniAnchorSideValid &&
                context.pendingMiniAnchorSide == MFSmallWindowMiniAnchorSideLeft;
            [context.presenter setNextMiniAnchorOnLeft:anchorLeft];
            NSError *initialMiniError = nil;
            if (![callbackCoordinator minimizeWithError:&initialMiniError]) {
                [self abortFloatingOpenForCoordinator:callbackCoordinator
                                     bundleIdentifier:bundleIdentifier
                                                reason:@"initial-mini-transition-failed"
                                               details:@{
                    @"error": initialMiniError.localizedDescription ?: @"",
                    @"anchorSide": anchorLeft ? @"left" : @"right"
                }
                                     restoreFullscreen:
                context.activeRequestStartedFromTargetFullscreen];
                return;
            }
            [self recordReportEvent:@"initial-mini-staged"
                            details:@{@"anchorSide": anchorLeft ? @"left" : @"right"}
                           terminal:NO];
        }
        // Initial Mini must reach its fixed left/right anchor before the local
        // launch card is aligned. Lightweight and Mini then crossfade from the
        // exact same unified role geometry as the live Shell.
        [self reconcileStartupCoverForBundleIdentifier:bundleIdentifier
                                        nativeHostSize:hostView.bounds.size
                                             presenter:context.presenter];
        [context.openTransaction advanceToState:
            MFSmallWindowOpenTransactionStateWaitingSurface
                                atDate:[NSDate date]];
        [[MFSmallWindowTaskBridge sharedBridge]
            beginProtectingSession:callbackCoordinator.activeSession];
        [self.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
        [self.router.retainedBackgroundTasks removeObjectForKey:
            bundleIdentifier];
        [self recordReportEvent:@"host-staged-waiting-first-layer"
                        details:@{
            @"hostClass": NSStringFromClass(hostView.class),
            @"source": MFSmallWindowRequestSourceName(source),
            @"exactExistingSceneOnly": @(exactSceneOnly),
            @"taskProtectionStartedAfterPresenterAttach": @YES,
            @"openTransaction": [context.openTransaction
                diagnosticSnapshotAtDate:[NSDate date]],
            @"session": MFSmallWindowSessionDiagnostics(
                callbackCoordinator.activeSession
            )
        }
                       terminal:NO];
        context.surfaceReadinessGeneration += 1;
        NSUInteger generation = context.surfaceReadinessGeneration;
        context.surfaceReadinessScheduleGeneration += 1;
        context.surfaceReadinessPollIndex = 0;
        context.surfaceReadinessStartedAt = [NSDate date];
        context.stagedHostGeometryReconciled = NO;
        [self recordReportEvent:@"client-surface-wait-started"
                        details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"representation": context.startupRepresentationMetadata ?: @{},
            @"shell": [context.presenter diagnosticSnapshot]
        }
                       terminal:NO];
        context.surfaceTimelineGeneration += 1;
        NSUInteger timelineGeneration = context.surfaceTimelineGeneration;
        [self sampleSurfaceTimelineForCoordinator:callbackCoordinator
                                         presenter:context.presenter
                                  bundleIdentifier:bundleIdentifier
                                        generation:timelineGeneration
                                       sampleIndex:0];
        [self scheduleSurfaceReadinessForCoordinator:callbackCoordinator
                                    bundleIdentifier:bundleIdentifier
                                          generation:generation
                                               delay:0.0];
    }];
}
