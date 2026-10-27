// The worker half of the lifecycle slice (audit D1, second step): what one
// bundle session does when the front display, a Workspace route or its own
// Scene changes; the root half (switcher occlusion, start, the per-root
// dispatch to every worker) stays in MFSmallWindowService+Lifecycle.inc.
- (void)handleLandscapeWorkspaceExitForReason:(NSString *)reason {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleLandscapeWorkspaceExitForReason:reason];
        });
        return;
    }
    MFSmallWindowService *router = self.router;
    if (router == nil || self.context == nil ||
        self.context.coordinator == nil) {
        return;
    }
    NSString *frontmostBundleIdentifier = @"";
    MFFrontmostApplicationResolutionState frontmostState =
        MFResolveFrontmostApplication(&frontmostBundleIdentifier, NULL);
    frontmostBundleIdentifier = frontmostBundleIdentifier ?: @"";
    NSString *hostBundleIdentifier =
        self.context.bootstrapUnderlayBundleIdentifier ?: @"";
    NSString *ownBundleIdentifier = self.context.bundleIdentifier ?: @"";
    BOOL unlocked = MFResolveSystemLockState(NULL) ==
        MFSystemLockStateResolutionUnlocked;
    BOOL hostLeft =
        frontmostState == MFFrontmostApplicationResolutionStateHome ||
        (frontmostState == MFFrontmostApplicationResolutionStateApplication &&
         frontmostBundleIdentifier.length > 0 &&
         ![frontmostBundleIdentifier isEqualToString:hostBundleIdentifier] &&
         ![frontmostBundleIdentifier isEqualToString:ownBundleIdentifier]);
    BOOL closes = hostLeft && unlocked && !router.admissionController.transitionInFlight;
    [self recordReportEvent:@"landscape-workspace-exited"
                    details:@{
        @"reason": reason ?: @"",
        @"frontmostState": @(frontmostState),
        @"frontmostBundleIdentifier": frontmostBundleIdentifier,
        @"hostBundleIdentifier": hostBundleIdentifier,
        @"unlocked": @(unlocked),
        @"routerTransitionInFlight": @(router.admissionController.transitionInFlight),
        @"closes": @(closes)
    }
                   terminal:NO];
    if (closes) {
        [router requestCloseWorker:self
                            reason:@"landscape-host-left-to-home"];
    }
}

- (void)handleFrontDisplayDidChange:(id)frontDisplay {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleFrontDisplayDidChange:frontDisplay];
        });
        return;
    }
    [self.context.presenter reconcileDisplayWorkspaceForReason:
        @"front-display-event"];
    if (self.context.activeReport == nil) {
        return;
    }
    NSString *frontmostBundleIdentifier =
        MFFrontmostApplicationBundleIdentifier();
    NSString *activeTarget =
        self.context.coordinator.activeRequest.bundleIdentifier ?:
            self.context.bundleIdentifier;
    BOOL bootstrapCompetingApplicationOwner =
        self.context.activeOpenUsesBootstrapHandoff &&
        self.context.bootstrapUnderlayKind !=
            MFSmallWindowBootstrapUnderlayKindUnresolved &&
        frontmostBundleIdentifier.length > 0 &&
        ![frontmostBundleIdentifier isEqualToString:activeTarget] &&
        (self.context.bootstrapUnderlayKind ==
                MFSmallWindowBootstrapUnderlayKindHome ||
         ![frontmostBundleIdentifier isEqualToString:
            self.context.bootstrapUnderlayBundleIdentifier]);
    if (bootstrapCompetingApplicationOwner &&
        !self.context.bootstrapUnderlayCompetingOwnerObserved) {
        self.context.bootstrapUnderlayCompetingOwnerObserved = YES;
        self.context.bootstrapUnderlayCompetingOwnerBundleIdentifier =
            frontmostBundleIdentifier;
        NSDictionary<NSString *, id> *competingOwnerDetails = @{
            @"frontmostBundleIdentifier": frontmostBundleIdentifier,
            @"targetBundleIdentifier": activeTarget ?: @"",
            @"expectedUnderlay": [self bootstrapUnderlaySnapshot],
            @"sticky": @YES
        };
        [self recordReportEvent:
            @"bootstrap-underlay-competing-owner-observed"
                        details:competingOwnerDetails
                       terminal:NO];
        [self abortBootstrapUnderlayForBundleIdentifier:activeTarget
                                                 reason:
            @"bootstrap-underlay-competing-owner-observed"
                                                details:
            competingOwnerDetails];
        return;
    }
    BOOL workspaceReacquiredDuringFloatingOpen =
        MFSmallWindowOpenRouteShouldAbortForTargetWorkspaceReacquisition(
            self.context.activeOpenRoute,
            self.context.surfaceLease.transferPhase ==
                MFSmallWindowSurfaceTransferPhaseSourceReleased) &&
        self.context.activeOpenUsesExactExistingScene &&
        self.context.openTransaction.state ==
            MFSmallWindowOpenTransactionStateWaitingSurface &&
        activeTarget.length > 0 &&
        [frontmostBundleIdentifier isEqualToString:activeTarget];
    if (workspaceReacquiredDuringFloatingOpen) {
        self.context.workspaceRouteReacquiredDuringFloatingOpen = YES;
    }
    if (self.context.activeWorkspaceHandoff == nil && activeTarget.length > 0 &&
        ![frontmostBundleIdentifier isEqualToString:activeTarget]) {
        self.context.activeRequestWorkspaceSourceBundleIdentifier =
            frontmostBundleIdentifier ?: @"";
    }
    BOOL matchedActiveHandoff = self.context.activeWorkspaceHandoff != nil &&
        [self.context.activeWorkspaceHandoff
            observeFrontmostBundleIdentifier:frontmostBundleIdentifier];
    [self recordReportEvent:@"front-display-did-change-observed"
                    details:@{
        @"frontDisplayClass": frontDisplay == nil ? @"" :
            NSStringFromClass([frontDisplay class]),
        @"frontDisplayToken": MFSmallWindowObjectToken(frontDisplay),
        @"frontmostBundleIdentifier": frontmostBundleIdentifier ?: @"",
        @"capturedWorkspaceUnderlayBundleIdentifier":
            self.context.activeRequestWorkspaceSourceBundleIdentifier ?: @"",
        @"matchedActiveHandoff": @(matchedActiveHandoff),
        @"workspaceReacquiredDuringFloatingOpen": @(
            workspaceReacquiredDuringFloatingOpen),
        @"observerOnly": @YES,
        @"switcherStateInferred": @NO,
        @"taskBridge": [[MFSceneTaskLifecycleBridge sharedBridge]
            diagnosticSnapshot]
    }
                   terminal:NO];
}

- (void)handleSceneHandle:(id)sceneHandle didDestroyScene:(id)scene {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleSceneHandle:sceneHandle didDestroyScene:scene];
        });
        return;
    }
    id<MFHostedSceneSession> activeSession =
        self.context.coordinator.activeSession ?:
        self.context.workspaceFullRetainedSession ?:
        [self.routingComponent retainedBackgroundTaskForBundleIdentifier:self.context.bundleIdentifier];
    id expectedHandle =
        [activeSession respondsToSelector:@selector(sceneHandleObject)] ?
            activeSession.sceneHandleObject : nil;
    id expectedScene =
        [activeSession respondsToSelector:@selector(sceneObject)] ?
            activeSession.sceneObject : nil;
    BOOL matchesActiveHandle = expectedHandle != nil &&
        sceneHandle != nil && expectedHandle == sceneHandle;
    BOOL matchesActiveScene = expectedScene != nil && scene != nil &&
        expectedScene == scene;
    MFSmallWindowSessionRecord *record =
        [self.router.routingComponent.sessionRegistry recordForBundleIdentifier:
            self.context.bundleIdentifier];
    NSString *destroyedHandleToken = MFSmallWindowObjectToken(sceneHandle);
    NSString *destroyedSceneToken = MFSmallWindowObjectToken(scene);
    BOOL matchesRetainedHandle = record.handleToken.length > 0 &&
        [record.handleToken isEqualToString:destroyedHandleToken];
    BOOL matchesRetainedScene = record.sceneToken.length > 0 &&
        [record.sceneToken isEqualToString:destroyedSceneToken];
    NSString *expectedProcessToken =
        MFSmallWindowSessionProcessToken(activeSession);
    BOOL processIdentityStable = record.processToken.length > 0 &&
        expectedProcessToken.length > 0 &&
        [record.processToken isEqualToString:expectedProcessToken];
    BOOL exactObjectPairDestroyed = matchesActiveHandle &&
        matchesActiveScene;
    BOOL exactTokenPairDestroyed = matchesRetainedHandle &&
        matchesRetainedScene;
    // The hook reports the exact handle receiver and destroyed Scene object
    // as one pair.  That pair is authoritative even if original teardown has
    // already cleared scene.clientProcess before our observer runs.
    BOOL exactSessionDestroyed = exactObjectPairDestroyed ||
        exactTokenPairDestroyed;
    if (self.context.activeReport != nil) {
        [self recordReportEvent:@"scene-did-destroy-observed"
                        details:@{
            @"sceneHandleClass": sceneHandle == nil ? @"" :
                NSStringFromClass([sceneHandle class]),
            @"sceneHandleToken": MFSmallWindowObjectToken(sceneHandle),
            @"sceneClass": scene == nil ? @"" :
                NSStringFromClass([scene class]),
            @"sceneToken": MFSmallWindowObjectToken(scene),
            @"expectedHandleToken": MFSmallWindowObjectToken(expectedHandle),
            @"expectedSceneToken": MFSmallWindowObjectToken(expectedScene),
            @"matchesActiveHandle": @(matchesActiveHandle),
            @"matchesActiveScene": @(matchesActiveScene),
            @"matchesRetainedHandle": @(matchesRetainedHandle),
            @"matchesRetainedScene": @(matchesRetainedScene),
            @"expectedProcessToken": expectedProcessToken ?: @"",
            @"recordProcessToken": record.processToken ?: @"",
            @"processIdentityStable": @(processIdentityStable),
            @"exactObjectPairDestroyed": @(exactObjectPairDestroyed),
            @"exactTokenPairDestroyed": @(exactTokenPairDestroyed),
            @"observerOnly": @(!exactSessionDestroyed),
            @"shellMutationIssued": @(exactSessionDestroyed),
            @"taskBridge": [[MFSceneTaskLifecycleBridge sharedBridge]
                diagnosticSnapshot]
        }
                       terminal:NO];
    }
    if (exactSessionDestroyed) {
        [self.router invalidateWorkerForDestroyedScene:self
                                           sceneHandle:sceneHandle
                                                 scene:scene];
    }
}

- (void)handleWorkspaceRouteObservation:
        (NSDictionary<NSString *, id> *)observation {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleWorkspaceRouteObservation:observation];
        });
        return;
    }
    if (![observation isKindOfClass:NSDictionary.class]) {
        return;
    }
    MFWorkspaceHandoffTransaction *transaction =
        self.context.activeWorkspaceHandoff;
    BOOL matchedActiveHandoff = transaction != nil &&
        [transaction observeWorkspaceRoute:observation];
    NSString *routeTarget = [observation[@"targetBundleIdentifier"]
        isKindOfClass:NSString.class] ?
        observation[@"targetBundleIdentifier"] : @"";
    NSString *routeStage = [observation[@"stage"]
        isKindOfClass:NSString.class] ? observation[@"stage"] : @"";
    NSString *activeFloatingTarget =
        self.context.coordinator.activeRequest.bundleIdentifier ?: @"";
    BOOL workspaceReacquiredDuringFloatingOpen =
        MFSmallWindowOpenRouteShouldAbortForTargetWorkspaceReacquisition(
            self.context.activeOpenRoute,
            self.context.surfaceLease.transferPhase ==
                MFSmallWindowSurfaceTransferPhaseSourceReleased) &&
        self.context.activeOpenUsesExactExistingScene &&
        self.context.openTransaction.state ==
            MFSmallWindowOpenTransactionStateWaitingSurface &&
        activeFloatingTarget.length > 0 &&
        [routeTarget isEqualToString:activeFloatingTarget] &&
        [routeStage isEqualToString:@"will-handle"];
    if (workspaceReacquiredDuringFloatingOpen) {
        self.context.workspaceRouteReacquiredDuringFloatingOpen = YES;
    }
    if (self.context.activeReport != nil) {
        [self recordReportEvent:@"workspace-open-route-observed"
                        details:@{
            @"route": observation,
            @"matchedActiveHandoff": @(matchedActiveHandoff),
            @"workspaceReacquiredDuringFloatingOpen": @(
                workspaceReacquiredDuringFloatingOpen),
            @"methodReturnIsCompletion": @NO,
            @"handoff": transaction == nil ? @{} :
                [transaction diagnosticSnapshot]
        }
                       terminal:NO];
    }
}
