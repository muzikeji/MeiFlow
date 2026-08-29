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
    self.context.activeRequestWorkspaceSourceBundleIdentifier =
        frontmostState == MFFrontmostApplicationResolutionStateApplication ?
            frontmostBundleIdentifier : @"";
    CGRect targetSceneFrame = CGRectFromString(
        [lifecycle[@"sceneFrame"] isKindOfClass:NSString.class] ?
            lifecycle[@"sceneFrame"] : @"");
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
    if (crossAspectWorkspaceBootstrapRequired) {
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
    BOOL exactOwnerHandoffCapabilityAvailable = targetFullscreenOwner &&
        uniqueIdentity && !CGRectIsEmpty(targetSceneFrame) &&
        CGRectGetWidth(targetSceneFrame) > CGRectGetHeight(targetSceneFrame);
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
                crossAspectWorkspaceBootstrapRequired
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
    resolutionDetails[@"ownerDecisionReason"] = usesExactOwnerHandoff ?
        @"exact-current-workspace-scene-capability-verified" :
        (usesWarmBootstrapHandoff ?
            @"exact-background-cross-aspect-bootstrap-handoff-v182" :
         (usesColdBootstrapHandoff ?
            @"authoritative-scene-absent-cold-bootstrap-handoff-v185" :
            @"interactive-underlay-requires-direct-system-scene"));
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
    NSLog(@"[MeiFlow] small-window route stage=selected-v182 contractRevision=186 bundle=%@ disposition=%lu route=%@ uniqueIdentity=%d retainedSession=%d exactRetained=%d exactExistingBackground=%d authoritativeSceneAbsent=%d sceneFrame=%@ scene=%@ handle=%@ process=%@ interactiveUnderlay=%d underlayKind=%ld underlayBundle=%@ underlayCaptured=%d crossAspectWorkspaceBootstrapRequired=%d exactHandoffCapability=%d warmCrossAspectBootstrapEligible=%d coldCrossAspectBootstrapEligible=%d currentMainOrientation=%ld currentMainBounds=%@ targetAspect=%ld workspaceWarmActivation=%d workspaceColdLaunch=%d workspaceActivation=%d assignmentTimeHandoff=1",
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
          usesAnyBootstrapHandoff);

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
        [self beginBootstrapUnderlayRestorationForBundleIdentifier:
                bundleIdentifier
                                                       fromSource:source];
        return;
    }
    [self.context.openTransaction advanceToState:
        MFSmallWindowOpenTransactionStatePreparingPresenter
                                atDate:[NSDate date]];
    [self continueOpeningBundleIdentifier:bundleIdentifier
                               fromSource:source
                          exactSceneOnly:NO];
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
    if (exactSceneOnly &&
        !self.context.activeOpenUsesBootstrapHandoff) {
        [self hideStartupPlaceholder];
        NSDictionary<NSString *, id> *skippedPlaceholder = @{
            @"available": @NO,
            @"route": @"not-used-for-exact-hot-scene-transfer",
            @"reason": @"same-running-app-must-not-show-cold-launch-screen"
        };
        [self recordReportEvent:@"startup-representation-skipped-for-hot-transfer"
                        details:@{
            @"representation": skippedPlaceholder,
            @"homeRemainsVisibleUntilFirstClientLayer": @YES
        }
                       terminal:NO];
    } else if (exactSceneOnly &&
               self.context.activeOpenUsesBootstrapHandoff) {
        [self recordReportEvent:
            @"startup-representation-skipped-for-bootstrap-handoff-v182"
                        details:@{
            @"representation": @{},
            @"visualScope": @"none",
            @"outsideInputPassThrough": @YES,
            @"fullScreenCoverUsed": @NO,
            @"largeStartupPlaceholderUsed": @NO,
            @"reason": @"system-bootstrap-is-visible-feedback"
        }
                       terminal:NO];
    } else if (!exactSceneOnly) {
        [self showStartupPlaceholderForBundleIdentifier:bundleIdentifier];
        [self recordReportEvent:(
             self.context.startupPlaceholderController.window == nil ?
             @"startup-representation-unavailable" :
             @"startup-representation-shown")
                        details:@{
            @"representation":
                self.context.startupPlaceholderController.metadata ?: @{}
        }
                       terminal:NO];
    }

    MFSmallWindowShellPresenter *presenter = [MFSmallWindowShellPresenter new];
    [presenter setSystemSwitcherVisuallyOccluded:
        self.router.switcherVisualOcclusionActive
                                          reason:@"presenter-created"];
    presenter.defersInitialRevealUntilClientLayer = YES;
    id<MFSceneSessionProviding> openingProvider = nil;
    if (exactSceneOnly &&
        self.context.activeOpenUsesSceneSurfaceHandoff) {
        openingProvider = [[MFSceneSurfaceHandoffSessionProvider alloc]
            initWithExpectedScene:self.context.expectedDemotionScene
                    expectedHandle:self.context.expectedDemotionHandle
             expectedClientProcess:
                self.context.expectedDemotionClientProcess];
    } else {
        openingProvider = self.sessionProvider;
    }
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
            [self hideStartupPlaceholder];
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
                NSLog(@"[MeiFlow] small-window evidence stage=cold-bootstrap-target-acquired-v185 bundle=%@ elapsed=%.3f leasePhase=%ld sameSceneHandoff=1 underlayRestoreAfterTargetAcquired=1 businessMutation=shared-make-before-break-target-acquired",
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
            NSLog(@"[MeiFlow] small-window evidence stage=bootstrap-handoff-target-acquired-v182 bundle=%@ elapsed=%.3f leasePhase=%ld underlayRestoreAfterTargetAcquired=1 largeStartupPlaceholderUsed=0 businessMutation=request-expected-underlay-after-make-before-break",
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
        // Initial Mini must reach its fixed left/right anchor before the local
        // launch card is aligned. Lightweight and Mini then crossfade from the
        // exact same unified role geometry as the live Shell.
        [self reconcileStartupPlaceholderForBundleIdentifier:bundleIdentifier
                                        nativeHostSize:hostView.bounds.size
                                             presenter:context.presenter];
        [context.openTransaction advanceToState:
            MFSmallWindowOpenTransactionStateWaitingSurface
                                atDate:[NSDate date]];
        [[MFSceneTaskLifecycleBridge sharedBridge]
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
            @"representation": context.startupPlaceholderController.metadata ?: @{},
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
