- (void)performOpenBundleIdentifier:(NSString *)bundleIdentifier
                         fromSource:(MFSmallWindowRequestSource)source {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self performOpenBundleIdentifier:bundleIdentifier fromSource:source];
        });
        return;
    }
    MFOpenTimelineMark(@"worker-open");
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
    self.context.activeOpenRoute = MFSmallWindowOpenRouteRejected;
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
        root.routingComponent.retainedBackgroundTasks[bundleIdentifier];
    id retainedScene = [retainedSession respondsToSelector:
        @selector(sceneObject)] ? retainedSession.sceneObject : nil;
    id retainedHandle = [retainedSession respondsToSelector:
        @selector(sceneHandleObject)] ? retainedSession.sceneHandleObject : nil;
    NSString *retainedProcessToken =
        MFSmallWindowSessionProcessToken(retainedSession);
    NSString *targetProcessToken =
        MFSmallWindowObjectToken(targetClientProcess);
    BOOL retainedIdentityMatches = retainedSession != nil &&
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
            @"retainedIdentityMatches": @(retainedIdentityMatches),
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
    // A retained object is only identity provenance. WorkspaceFull and
    // running-background are current system facts, not properties of a cache.
    BOOL exactRetainedBackgroundTask = retainedIdentityMatches &&
        targetSceneSafelyNotForeground && ownerDisposition ==
            MFSmallWindowOwnerResolutionDispositionExistingNotForeground;
    BOOL targetFullscreenOwner = ownerDisposition ==
        MFSmallWindowOwnerResolutionDispositionWorkspaceFull;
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
    resolutionDetails[@"targetFullscreenOwner"] = @(targetFullscreenOwner);
    resolutionDetails[@"exactRetainedBackgroundTask"] = @(exactRetainedBackgroundTask);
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
    self.context.activeRequestWorkspaceSourceBundleIdentifier =
        frontmostState == MFFrontmostApplicationResolutionStateApplication ?
            frontmostBundleIdentifier : @"";
    NSInteger currentMainOrientation = UIInterfaceOrientationUnknown;
    BOOL currentMainOrientationResolved =
        MFResolveMainDisplayInterfaceOrientation(
            &currentMainOrientation, NULL);
    CGSize currentMainBounds = UIScreen.mainScreen.bounds.size;
    MFSmallWindowOrientationAspect currentMainAspect =
        currentMainOrientationResolved ?
            (UIInterfaceOrientationIsLandscape(
                (UIInterfaceOrientation)currentMainOrientation) ?
                    MFSmallWindowOrientationAspectLandscape :
                    MFSmallWindowOrientationAspectPortrait) :
            (currentMainBounds.width > currentMainBounds.height ?
                MFSmallWindowOrientationAspectLandscape :
                MFSmallWindowOrientationAspectPortrait);
    NSDictionary<NSString *, id> *targetOrientationPolicy =
        MFSmallWindowInstalledOrientationPolicy(
            bundleIdentifier, currentMainOrientation) ?: @{};
    MFSmallWindowOrientationAspect targetOrientationAspect =
        (MFSmallWindowOrientationAspect)[
            targetOrientationPolicy[@"aspectValue"] integerValue];
    BOOL targetOrientationConstrained =
        [targetOrientationPolicy[@"constrained"] boolValue] &&
        (targetOrientationAspect ==
                MFSmallWindowOrientationAspectPortrait ||
         targetOrientationAspect ==
                MFSmallWindowOrientationAspectLandscape);
    BOOL interactiveUnderlayRequired = !targetFullscreenOwner;
    BOOL crossAspectWorkspaceBootstrapRequired =
        interactiveUnderlayRequired && targetOrientationConstrained &&
        targetOrientationAspect != currentMainAspect;
    NSDictionary<NSString *, id> *bootstrapUnderlayDetails = nil;
    BOOL bootstrapUnderlayCaptured = NO;
    if (interactiveUnderlayRequired) {
        bootstrapUnderlayCaptured =
            [self captureBootstrapUnderlayForTargetBundleIdentifier:
                    bundleIdentifier
                                                   frontmostState:
                    frontmostState
                                        frontmostBundleIdentifier:
                    frontmostBundleIdentifier
                                                           details:
                    &bootstrapUnderlayDetails];
    } else {
        [self clearBootstrapUnderlayWithReason:
            @"cross-aspect-bootstrap-not-required"];
        if (targetFullscreenOwner) {
            self.context.bootstrapUnderlayKind =
                MFSmallWindowBootstrapUnderlayKindHome;
            self.context.bootstrapUnderlayBundleIdentifier =
                @"com.apple.springboard";
        }
    }
    BOOL exactBackgroundCrossAspectBootstrapEligible =
        exactExistingBackgroundTask && uniqueIdentity &&
        bootstrapUnderlayCaptured &&
        targetOrientationConstrained &&
        targetOrientationAspect != currentMainAspect;
    MFSmallWindowColdBootstrapEligibilityInputs coldEligibilityInputs = {
        .underlayKind = self.context.bootstrapUnderlayKind,
        .applicationUnderlayIdentityComplete =
            self.context.bootstrapUnderlayKind !=
                MFSmallWindowBootstrapUnderlayKindApplication ||
            (self.context.bootstrapUnderlayScene != nil &&
             self.context.bootstrapUnderlayHandle != nil &&
             self.context.bootstrapUnderlayClientProcess != nil),
        .ownerDispositionIsSceneAbsent =
            ownerDisposition ==
                MFSmallWindowOwnerResolutionDispositionSceneAbsent,
        .targetSceneAuthoritativelyAbsent =
            targetSceneAuthoritativelyAbsent,
        .handlesEnumerable = handlesEnumerable,
        .enumerationCompleted = enumerationComplete,
        .handleContractFailureCount =
            [identity[@"handleContractFailureCount"]
                unsignedIntegerValue],
        .targetHandleCount = targetHandleCount,
        .uniqueIdentityAvailable = uniqueIdentity,
        .retainedSessionPresent = retainedSession != nil,
        .targetOrientationConstrained = targetOrientationConstrained,
        .targetAspectValue = (int)targetOrientationAspect,
        .underlayAspectValue = (int)currentMainAspect
    };
    BOOL authoritativeColdCrossAspectBootstrapEligible =
        MFSmallWindowColdBootstrapIsEligible(coldEligibilityInputs);
    // The source Surface leases and exact identity are verified by the handoff
    // provider. A landscape Scene may keep a portrait native reference frame.
    BOOL exactOwnerHandoffCapabilityAvailable = targetFullscreenOwner &&
        uniqueIdentity && targetScene != nil && targetHandle != nil &&
        targetClientProcess != nil;
    BOOL directExistingSceneContractAvailable =
        (exactExistingBackgroundTask || exactRetainedBackgroundTask) &&
        uniqueIdentity && targetSceneSafelyNotForeground &&
        ownerDisposition == MFSmallWindowOwnerResolutionDispositionExistingNotForeground &&
        bootstrapUnderlayCaptured &&
        [MFExistingSceneSessionProvider canResumeScene:targetScene
                                                handle:targetHandle
                                         clientProcess:targetClientProcess];
    BOOL directColdSceneContractAvailable =
        interactiveUnderlayRequired && bootstrapUnderlayCaptured &&
        ownerDisposition == MFSmallWindowOwnerResolutionDispositionSceneAbsent &&
        targetSceneAuthoritativelyAbsent && enumerationComplete &&
        targetHandleCount == 0 && !uniqueIdentity && retainedSession == nil &&
        [targetOrientationPolicy[@"resolved"] boolValue] &&
        NSClassFromString(@"BSCanonicalOrientationMapResolver") != Nil;
    MFSmallWindowOpenRoute openRoute = MFSmallWindowResolveOpenRoute(
        (MFSmallWindowOpenRouteInputs){
            .requestValid = YES,
            .ownerResolutionAuthoritative = YES,
            .targetIsCurrentWorkspaceOwner = targetFullscreenOwner,
            .exactSceneIdentityAvailable = uniqueIdentity,
            .exactOwnerHandoffCapabilityAvailable =
                exactOwnerHandoffCapabilityAvailable,
            .interactiveUnderlayRequired = interactiveUnderlayRequired,
            .exactBackgroundCrossAspectBootstrapEligible =
                exactBackgroundCrossAspectBootstrapEligible,
            .authoritativeColdCrossAspectBootstrapEligible =
                authoritativeColdCrossAspectBootstrapEligible,
            .crossAspectWorkspaceBootstrapRequired =
                crossAspectWorkspaceBootstrapRequired,
            .directExistingSceneContractAvailable =
                directExistingSceneContractAvailable,
            .directColdSceneContractAvailable = directColdSceneContractAvailable
        }
    );
    if (openRoute == MFSmallWindowOpenRouteRejected) {
        self.context.ownerResolutionInFlight = NO;
        [self finishOpenTransactionWithFailureReason:
            @"open-route-policy-rejected"];
        resolutionDetails[@"reason"] = @"open-route-policy-rejected";
        resolutionDetails[@"openRoute"] = [NSString stringWithUTF8String:
            MFSmallWindowOpenRouteName(openRoute)] ?: @"rejected";
        [self clearBootstrapUnderlayWithReason:
            @"open-route-policy-rejected"];
        [self recordReportEvent:@"open-route-policy-rejected"
                        details:[resolutionDetails copy]
                       terminal:YES];
        return;
    }
    BOOL usesExactOwnerHandoff =
        openRoute == MFSmallWindowOpenRouteExactOwnerHandoff;
    BOOL usesWarmBootstrapHandoff = openRoute ==
        MFSmallWindowOpenRouteCrossAspectBootstrapHandoff;
    BOOL usesColdBootstrapHandoff = openRoute ==
        MFSmallWindowOpenRouteCrossAspectColdBootstrapHandoff;
    BOOL usesAnyBootstrapHandoff =
        usesWarmBootstrapHandoff || usesColdBootstrapHandoff;
    BOOL stageTargetBeforeSourceRelease =
        MFSmallWindowOpenRouteCanStageTargetBeforeSourceRelease(
            openRoute, targetFullscreenOwner);
    self.context.activeOpenRoute = openRoute;
    self.context.activeOpenUsesSceneSurfaceHandoff = usesExactOwnerHandoff;
    self.context.activeOpenUsesBootstrapHandoff =
        usesAnyBootstrapHandoff;
    self.context.activeOpenUsesColdBootstrapHandoff =
        usesColdBootstrapHandoff;
    self.context.expectedDemotionScene = uniqueIdentity ? targetScene : nil;
    self.context.expectedDemotionHandle = uniqueIdentity ? targetHandle : nil;
    self.context.expectedDemotionClientProcess =
        uniqueIdentity ? targetClientProcess : nil;

    MFSmallWindowUnderlayPolicy underlayPolicy =
        self.context.bootstrapUnderlayKind ==
            MFSmallWindowBootstrapUnderlayKindHome ||
        targetFullscreenOwner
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
    if (!usesAnyBootstrapHandoff) {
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
        [self clearBootstrapUnderlayWithReason:
            @"floating-surface-lease-prepare-failed"];
        [self recordReportEvent:@"floating-surface-lease-prepare-failed"
                        details:[resolutionDetails copy]
                       terminal:YES];
        return;
    }

    self.context.ownerResolutionInFlight = NO;
    NSString *ownerDecision = [NSString stringWithUTF8String:
        MFSmallWindowOpenRouteName(openRoute)] ?: @"rejected";
    resolutionDetails[@"ownerDecision"] = ownerDecision;
    resolutionDetails[@"directExistingSceneContractAvailable"] = @(directExistingSceneContractAvailable);
    if ((exactExistingBackgroundTask || exactRetainedBackgroundTask) && uniqueIdentity) {
        // 456 (B32): which condition kept an exact background Scene off the
        // direct route (Douyin took the cross-aspect bootstrap with a
        // lifecycle identical to WeChat's).
        NSDictionary<NSString *, id> *gate =
            [MFExistingSceneSessionProvider resumeGateDiagnosticsForScene:targetScene
                                                                   handle:targetHandle
                                                            clientProcess:targetClientProcess];
        resolutionDetails[@"existingSceneResumeGate"] = gate;
        if (![gate[@"canResume"] boolValue]) {
            NSMutableArray<NSString *> *failed = [NSMutableArray array];
            for (NSString *key in @[@"mainThread", @"identifierValid", @"identifierMatchesHandle",
                                    @"handleSceneMatches", @"clientProcessMatches", @"managerSceneMatches",
                                    @"legacy", @"processRunning", @"notForeground", @"geometryValid",
                                    @"updateTransactionClassPresent"]) {
                if (![gate[key] boolValue]) [failed addObject:key];
            }
            NSLog(@"[MeiFlow] small-window existing-scene-resume-gate-v456 bundle=%@ failed=%@ settings=%@ orientation=%@",
                  bundleIdentifier ?: @"", [failed componentsJoinedByString:@","], gate[@"settingsClass"], gate[@"orientation"]);
        }
    }
    resolutionDetails[@"directColdSceneContractAvailable"] = @(directColdSceneContractAvailable);
    resolutionDetails[@"ownerDecisionReason"] = usesExactOwnerHandoff ?
        @"exact-current-workspace-scene-capability-verified" :
        (usesWarmBootstrapHandoff ?
            @"exact-background-cross-aspect-bootstrap-handoff-v182" :
         (usesColdBootstrapHandoff ?
            @"authoritative-scene-absent-cold-bootstrap-handoff-v185" :
            (openRoute == MFSmallWindowOpenRouteDirectExistingScene ?
                @"exact-background-scene-native-contract-resume" :
                (openRoute == MFSmallWindowOpenRouteDirectColdScene ?
                    @"cold-native-scene-without-workspace-activation" :
                    @"interactive-underlay-requires-direct-system-scene"))));
    resolutionDetails[@"workspaceColdLaunchRequired"] = @(
        usesColdBootstrapHandoff);
    resolutionDetails[@"workspaceWarmActivationRequired"] = @(
        usesWarmBootstrapHandoff);
    resolutionDetails[@"targetOrientationPolicy"] =
        targetOrientationPolicy;
    resolutionDetails[@"currentMainOrientationResolved"] = @(
        currentMainOrientationResolved);
    resolutionDetails[@"currentMainOrientation"] = @(
        currentMainOrientation);
    resolutionDetails[@"currentMainBounds"] =
        NSStringFromCGSize(currentMainBounds);
    resolutionDetails[
        @"exactBackgroundCrossAspectBootstrapEligible"] = @(
            exactBackgroundCrossAspectBootstrapEligible);
    resolutionDetails[
        @"authoritativeColdCrossAspectBootstrapEligible"] = @(
            authoritativeColdCrossAspectBootstrapEligible);
    resolutionDetails[@"crossAspectWorkspaceBootstrapRequired"] = @(
        crossAspectWorkspaceBootstrapRequired);
    resolutionDetails[@"bootstrapUnderlayCaptured"] = @(
        bootstrapUnderlayCaptured);
    resolutionDetails[@"bootstrapUnderlay"] =
        bootstrapUnderlayDetails ?: [self bootstrapUnderlaySnapshot];
    resolutionDetails[@"interactiveUnderlayRequired"] = @(
        interactiveUnderlayRequired);
    resolutionDetails[@"exactOwnerHandoffCapabilityAvailable"] = @(
        exactOwnerHandoffCapabilityAvailable);
    resolutionDetails[@"directSystemSceneAllowed"] = @(
        !usesAnyBootstrapHandoff);
    resolutionDetails[@"stageTargetBeforeSourceRelease"] = @(
        stageTargetBeforeSourceRelease);
    resolutionDetails[@"openTransactionStarted"] = @YES;
    resolutionDetails[@"surfaceLease"] =
        MFSmallWindowSurfaceLeaseSnapshot(
            [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier);
    [self recordReportEvent:@"open-owner-classified"
                    details:[resolutionDetails copy]
                   terminal:NO];
    MFOpenTimelineMark(@"route-selected");
    NSLog(@"[MeiFlow] small-window route stage=selected-v182 contractRevision=186 bundle=%@ disposition=%lu route=%@ uniqueIdentity=%d retainedSession=%d exactRetained=%d exactExistingBackground=%d authoritativeSceneAbsent=%d sceneFrame=%@ scene=%@ handle=%@ process=%@ interactiveUnderlay=%d underlayKind=%ld underlayBundle=%@ underlayCaptured=%d crossAspectWorkspaceBootstrapRequired=%d exactHandoffCapability=%d warmCrossAspectBootstrapEligible=%d coldCrossAspectBootstrapEligible=%d currentMainOrientation=%ld currentMainBounds=%@ targetAspect=%ld workspaceWarmActivation=%d workspaceColdLaunch=%d workspaceActivation=%d assignmentTimeHandoff=%d",
          bundleIdentifier,
          (unsigned long)ownerDisposition,
          ownerDecision,
          uniqueIdentity,
          retainedSession != nil,
          exactRetainedBackgroundTask,
          exactExistingBackgroundTask,
          targetSceneAuthoritativelyAbsent,
          lifecycle[@"sceneFrame"] ?: @"",
          sceneToken,
          handleToken,
          clientProcessToken,
          interactiveUnderlayRequired,
          (long)self.context.bootstrapUnderlayKind,
          self.context.bootstrapUnderlayBundleIdentifier ?: @"",
          bootstrapUnderlayCaptured,
          crossAspectWorkspaceBootstrapRequired,
          exactOwnerHandoffCapabilityAvailable,
          exactBackgroundCrossAspectBootstrapEligible,
          authoritativeColdCrossAspectBootstrapEligible,
          (long)currentMainOrientation,
          NSStringFromCGSize(currentMainBounds),
          (long)targetOrientationAspect,
          usesWarmBootstrapHandoff,
          usesColdBootstrapHandoff,
          usesAnyBootstrapHandoff,
          usesAnyBootstrapHandoff || usesExactOwnerHandoff);

    if (!usesExactOwnerHandoff) {
        // Only the exact live hand-over adopts the takeover's card.
        [[MFFullscreenShrinkTakeover sharedTakeover] cancelForBundleIdentifier:bundleIdentifier
                                                                         reason:@"route-not-live-handoff"];
    }
    if (usesWarmBootstrapHandoff) {
        [self.context.openTransaction advanceToState:
            MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease
                                        atDate:[NSDate date]];
        [self beginBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                               fromSource:source];
        return;
    }
    if (usesColdBootstrapHandoff) {
        [self beginColdBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                               fromSource:source];
        return;
    }

    if (targetFullscreenOwner) {
        if (stageTargetBeforeSourceRelease && usesExactOwnerHandoff && self.context.interactiveShrink == nil) {
            MFSmallWindowInteractiveShrink *move=[MFSmallWindowInteractiveShrink new];
            move.bundleIdentifier=bundleIdentifier;
            move.ended=YES; // Programmatic Full -> floating uses the same live path.
            self.context.interactiveShrink=move;
        }
        if (self.context.interactiveShrink != nil) {
            MFSmallWindowInteractiveShrink *interaction = self.context.interactiveShrink;
            id sourceView = [[MFSceneOwnerHandoffController sharedController]
                nativeSourceViewForExactScene:self.context.expectedDemotionScene];
            // The commit-time capture is the pose the user last saw; SpringBoard
            // is already springing its cancelled card back by now.
            BOOL commitCapture = usesExactOwnerHandoff && interaction.grabActive &&
                interaction.grabSourceView == sourceView;
            if (!commitCapture && interaction.grabActive) {
                [[MFFullscreenShrinkTakeover sharedTakeover] cancelForBundleIdentifier:bundleIdentifier
                    reason:usesExactOwnerHandoff ? @"route-source-differs" : @"route-not-live-handoff"];
                [interaction endGrab];
            }
            BOOL captured = commitCapture || [interaction captureSourceView:sourceView];
            [self recordReportEvent:@"fullscreen-source-geometry-captured"
                details:@{@"captured":@(captured), @"sourceViewPresent":@(sourceView!=nil),
                    @"captureFailureReason":interaction.captureFailureReason ?: @"",
                    @"commitTimeCapture":@(commitCapture),
                    @"exactOwnerHandoff":@(usesExactOwnerHandoff)} terminal:NO];
        }
        if (stageTargetBeforeSourceRelease) {
            [self.context.openTransaction advanceToState:
                MFSmallWindowOpenTransactionStatePreparingPresenter
                                        atDate:[NSDate date]];
            [self continueOpeningBundleIdentifier:bundleIdentifier
                                       fromSource:source
                                  exactSceneOnly:YES];
        } else {
            [self.context.openTransaction advanceToState:
                MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease
                                        atDate:[NSDate date]];
            NSLog(@"[MeiFlow] small-window route stage=source-release-first-v172 bundle=%@ route=%@ leaseOwner=%ld leaseTarget=%ld leasePhase=%ld providerCreated=0 workspaceActivation=0",
                  bundleIdentifier,
                  ownerDecision,
                  (long)self.context.surfaceLease.owner,
                  (long)self.context.surfaceLease.targetOwner,
                  (long)self.context.surfaceLease.transferPhase);
        }
        if (self.context.interactiveShrink == nil || !self.context.interactiveShrink.sourceCaptured) {
            [self beginBootstrapUnderlayRestorationForBundleIdentifier:bundleIdentifier fromSource:source];
        }

        return;
    }
    [self.context.openTransaction advanceToState:
        MFSmallWindowOpenTransactionStatePreparingPresenter
                                atDate:[NSDate date]];
    [self continueOpeningBundleIdentifier:bundleIdentifier
                               fromSource:source
                          exactSceneOnly:openRoute == MFSmallWindowOpenRouteDirectExistingScene];
}


- (void)continueOpeningBundleIdentifier:(NSString *)bundleIdentifier
                              fromSource:(MFSmallWindowRequestSource)source
                         exactSceneOnly:(BOOL)exactSceneOnly {
    // Latch the owner-preservation policy before any precondition can fail.
    // Otherwise an exact WorkspaceFull -> floating attempt rejected at this
    // first gate would incorrectly fall into the cold/destructive abort path.
    self.context.activeOpenUsesExactExistingScene = exactSceneOnly;
    BOOL surfaceTargetCanBeStaged = MFSmallWindowSurfaceLeaseCanStageTarget(
        [self.context surfaceLeasePointer],
        MFSmallWindowSurfaceOwnerMeiFlowFloating);
    if (bundleIdentifier.length == 0 || self.context.coordinator != nil ||
        self.context.openTransaction.state !=
            MFSmallWindowOpenTransactionStatePreparingPresenter ||
        !surfaceTargetCanBeStaged) {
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
    NSLog(@"[MeiFlow] small-window route stage=target-staging-admitted-v172 bundle=%@ exactSceneOnly=%d leaseOwner=%ld leaseSource=%ld leaseTarget=%ld leasePhase=%ld leaseGeneration=%llu",
          bundleIdentifier,
          exactSceneOnly,
          (long)self.context.surfaceLease.owner,
          (long)self.context.surfaceLease.sourceOwner,
          (long)self.context.surfaceLease.targetOwner,
          (long)self.context.surfaceLease.transferPhase,
          (unsigned long long)self.context.surfaceLease.generation);
    self.context.workspaceRouteReacquiredDuringFloatingOpen = NO;
    BOOL nativeColdPresentation = self.context.activeOpenRoute ==
        MFSmallWindowOpenRouteDirectColdScene;
    // Cold starts may stage the system's own launch UIView before issuance.
    // No local LaunchScreen rasterization or icon substitution is used.
    [self recordReportEvent:@"startup-native-surface-only" details:@{
        @"bundleIdentifier":bundleIdentifier,
        @"staticRepresentationUsed":@NO,
        @"waitingDisplay":nativeColdPresentation ? @"system-native-startup-view-if-available" : @"existing-underlay"
    } terminal:NO];

    MFOpenTimelineMark(@"presenter-create");
    MFSmallWindowShellPresenter *presenter = [MFSmallWindowShellPresenter new];
    [presenter setSystemSwitcherVisuallyOccluded:
        self.router.routingComponent.switcherVisualOcclusionActive
                                          reason:@"presenter-created"];
    presenter.defersInitialRevealUntilClientLayer = YES;
    presenter.interactiveShrink = self.context.interactiveShrink;
    presenter.launcherAppSelectionExpanded = self.routingComponent.launcherController.appSelectionExpanded;
    presenter.initialRevealPreservesGeometry = nativeColdPresentation;
    presenter.nativeStartupStartsMinimized = self.context.pendingInitialPresentation == MFSmallWindowInitialPresentationMini;
    presenter.nativeStartupMiniOnLeft = self.context.pendingMiniAnchorSideValid && self.context.pendingMiniAnchorSide == MFSmallWindowMiniAnchorSideLeft;
    id<MFSceneSessionProviding> openingProvider = nil;
    if (exactSceneOnly &&
        self.context.activeOpenUsesSceneSurfaceHandoff) {
        openingProvider = [[MFSceneSurfaceHandoffSessionProvider alloc]
            initWithExpectedScene:self.context.expectedDemotionScene
                    expectedHandle:self.context.expectedDemotionHandle
             expectedClientProcess:
                self.context.expectedDemotionClientProcess];
        ((MFSceneSurfaceHandoffSessionProvider *)openingProvider).preparesPresentationBeforeActivation =
            self.context.activeRequestStartedFromTargetFullscreen && self.context.interactiveShrink.sourceCaptured;
    } else if (self.context.activeOpenRoute == MFSmallWindowOpenRouteDirectExistingScene) {
        openingProvider = [[MFExistingSceneSessionProvider alloc]
            initWithExpectedScene:self.context.expectedDemotionScene
            handle:self.context.expectedDemotionHandle
            clientProcess:self.context.expectedDemotionClientProcess];
    } else if (self.context.activeOpenRoute == MFSmallWindowOpenRouteDirectColdScene) {
        openingProvider = [[MFIOS17SceneSessionProvider alloc] initForNativeColdStart];
    } else {
        openingProvider = self.sessionProvider;
    }
    MFSmallWindowCoordinator *coordinator = [[MFSmallWindowCoordinator alloc]
        initWithSessionProvider:openingProvider presenter:presenter];
    [self replacePresenter:presenter inContext:self.context];
    MFOpenTimelineMark(@"presenter-created");
    [self.router reconcileContentLayoutForWorker:self state:nil];
    MFOpenTimelineMark(@"content-layout-reconciled");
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
    [self.routingComponent.launcherController setHiddenForActiveWindow:NO];

    MFSmallWindowSessionContext *callbackContext = self.context;
    NSUInteger callbackGeneration = [self.workerComponent
        advanceCallbackGeneration];
    MFSmallWindowSessionRecord *callbackRecord =
        [self.router.routingComponent.sessionRegistry recordForBundleIdentifier:
            callbackContext.bundleIdentifier];
    if (callbackRecord.sessionContext == callbackContext) {
        callbackRecord.operationGeneration = callbackGeneration;
    }
    __weak typeof(self) weakSelf = self;
    __weak MFSmallWindowSessionContext *weakCallbackContext = callbackContext;
    __weak MFSmallWindowCoordinator *weakCallbackCoordinator = coordinator;
    __weak MFSmallWindowShellPresenter *weakInputPresenter = presenter;
    presenter.globalInputExclusionRectsProvider = ^NSArray<NSValue *> *{
        __strong typeof(weakSelf) self = weakSelf;
        return [self.router globalInputExclusionRectsForPresenter:weakInputPresenter] ?: @[];
    };
    presenter.yieldToWorkspaceRequestHandler = ^{
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowSessionContext *context = weakCallbackContext;
        MFSmallWindowCoordinator *callbackCoordinator = weakCallbackCoordinator;
        if ([self validateCallbackContext:context generation:callbackGeneration coordinator:callbackCoordinator]) {
            [self.router requestRoleChangeForWorker:self action:MFSmallWindowRoleActionYieldToWorkspace];
        }
    };
    presenter.landscapeWorkspaceExitHandler = ^(NSString *exitReason) {
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowSessionContext *context = weakCallbackContext;
        MFSmallWindowCoordinator *callbackCoordinator = weakCallbackCoordinator;
        if ([self validateCallbackContext:context generation:callbackGeneration coordinator:callbackCoordinator]) {
            [self handleLandscapeWorkspaceExitForReason:exitReason];
        }
    };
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
            // Public open admission makes this tap a fresh user intent. The
            // original source remains diagnostic provenance, never authority
            // to resume the notification that originally created this window.
            // While the floating owner is still being committed the router
            // would hold this tap; the role changes now and the queued open
            // only focuses.
            [self restoreLightweightBeforeFloatingCommitForCoordinator:callbackCoordinator];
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
            [self.router requestRoleChangeForWorker:self
                action:MFSmallWindowRoleActionFullscreen];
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
            [MFKeyboardStateBridge requestDismissalForActiveTarget];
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
            if ([event isEqualToString:@"dock-user-conversation-selection"]) {
                [self prepareForUserDockSelectionFromWorker:self];
            }
            [self recordReportEvent:event details:details terminal:NO];
        }
    };
    presenter.quickSessionDockVisibilityHandler = ^(BOOL visible) {
        __strong typeof(weakSelf) self = weakSelf;
        [self.routingComponent.launcherController
            setLandscapeQuickSessionDockVisible:visible];
    };

    MFSmallWindowRequest *request = [[MFSmallWindowRequest alloc]
        initWithRequestIdentifier:self.context.operationRequestIdentifier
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
        MFOpenTimelineMark(@"host-staged");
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
        if (context.activeOpenUsesBootstrapHandoff &&
            context.bootstrapHandoffRestoreUnderlayAfterTargetAcquired) {
            context.bootstrapHandoffRestoreUnderlayAfterTargetAcquired = NO;
            NSDate *bootstrapStartedAt =
                context.bootstrapHandoffStartedAt;
            NSTimeInterval elapsed = bootstrapStartedAt == nil ? 0.0 :
                -bootstrapStartedAt.timeIntervalSinceNow;
            if (context.activeOpenUsesColdBootstrapHandoff) {
                [self recordReportEvent:
                    @"cold-bootstrap-target-acquired-v185"
                                details:@{
                    @"bundleIdentifier": bundleIdentifier,
                    @"elapsedSeconds": @(MAX(0.0, elapsed)),
                    @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                        [context surfaceLeasePointer],
                        context.surfaceLeaseBundleIdentifier),
                    @"sameSceneHandoff": @YES,
                    @"underlayRestoreAfterTargetAcquired": @YES,
                    @"bootstrapUnderlay": [self bootstrapUnderlaySnapshot]
                }
                               terminal:NO];
                MFVerboseLog(@"[MeiFlow] small-window evidence stage=cold-bootstrap-target-acquired-v185 bundle=%@ elapsed=%.3f leasePhase=%ld sameSceneHandoff=1 underlayRestoreAfterTargetAcquired=1 businessMutation=shared-make-before-break-target-acquired",
                      bundleIdentifier,
                      elapsed,
                      (long)context.surfaceLease.transferPhase);
            }
            [self recordReportEvent:
                @"bootstrap-handoff-target-acquired-v182"
                            details:@{
                @"bundleIdentifier": bundleIdentifier,
                @"elapsedSeconds": @(MAX(0.0, elapsed)),
                @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                    [context surfaceLeasePointer],
                    context.surfaceLeaseBundleIdentifier),
                @"sourceAuthority":
                    @"assignment-time-native-presenter",
                @"underlayRestoreAfterTargetAcquired": @YES,
                @"bootstrapUnderlay": [self bootstrapUnderlaySnapshot],
                @"largeStartupPlaceholderUsed": @NO
            }
                           terminal:NO];
            MFVerboseLog(@"[MeiFlow] small-window evidence stage=bootstrap-handoff-target-acquired-v182 bundle=%@ elapsed=%.3f leasePhase=%ld underlayRestoreAfterTargetAcquired=1 largeStartupPlaceholderUsed=0 businessMutation=request-expected-underlay-after-make-before-break",
                  bundleIdentifier,
                  elapsed,
                  (long)context.surfaceLease.transferPhase);
            [self beginBootstrapUnderlayRestorationForBundleIdentifier:
                    bundleIdentifier
                                                           fromSource:
                    context.bootstrapHandoffRequestSource];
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
        if (context.interactiveShrink.sourceCaptured && !context.bootstrapUnderlayRestoreIssued) {
            MFOpenTimelineMark(@"live-preview");
            if ([context.presenter beginInteractiveShrinkPreviewForSession:callbackCoordinator.activeSession]) {
                [self beginBootstrapUnderlayRestorationForBundleIdentifier:bundleIdentifier fromSource:source];
            } else {
                [self recordReportEvent:@"prepared-receiver-awaiting-content-v353"
                    details:@{@"geometryIsNotContentReady":@YES,@"underlayReleaseIssued":@NO} terminal:NO];
            }
        }
        // Initial geometry/role belongs directly to the real native Host.
        [context.openTransaction advanceToState:
            MFSmallWindowOpenTransactionStateWaitingSurface
                                atDate:[NSDate date]];
        [[MFSceneTaskLifecycleBridge sharedBridge]
            beginProtectingSession:callbackCoordinator.activeSession];
        [self.routingComponent.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
        [self.router.routingComponent.retainedBackgroundTasks removeObjectForKey:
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
        context.stagedHostGeometryReconciled = context.interactiveShrink.sourceCaptured && context.presenter.hostRevealed;
        [self recordReportEvent:@"client-surface-wait-started"
                        details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"representation": @{},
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
