- (void)preserveCurrentWorkspaceForKeepAliveCloseBundleIdentifier:
        (NSString *)bundleIdentifier record:(MFSmallWindowSessionRecord *)record {
    // Closing or retiring a floating role is not an instruction to activate
    // the App/Home that happened to be underneath when it was first opened.
    [self recordReportEvent:@"close-current-workspace-preserved"
                    details:@{
        @"bundleIdentifier": bundleIdentifier ?: @"",
        @"historicalUnderlayIgnored": @(record.underlayBundleIdentifier.length > 0),
        @"workspaceMutationRequested": @NO
    } terminal:NO];
}

- (void)beginKeepAliveCloseForCoordinator:
        (MFSmallWindowCoordinator *)coordinator
                                  session:
        (id<MFHostedSceneSession>)session
                                   reason:(NSString *)reason {
    if (self.context.coordinator != coordinator || session == nil ||
        coordinator.activeSession != session) {
        return;
    }
    if(self.context.presenter != nil && !self.context.presenter.liveDismissalStarted) {
        self.routingComponent.keepAliveCloseInFlight=YES;
        __block BOOL continued=NO;
        __weak typeof(self) weakSelf=self;
        dispatch_block_t continueClose=^{
            if(continued)return;
            continued=YES;
            __strong typeof(weakSelf) self=weakSelf;
            if(self.context.coordinator==coordinator && coordinator.activeSession==session)
                [self beginKeepAliveCloseForCoordinator:coordinator session:session reason:reason];
        };
        [self.context.presenter animateLiveDismissalWithCompletion:continueClose];
        // A paused display or an interrupted visual driver cannot retain the
        // required close forever. This is a cleanup deadline, not an owner ACK.
        if(!continued) dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(0.4*NSEC_PER_SEC)),
            dispatch_get_main_queue(), continueClose);
        return;
    }
    NSString *bundleIdentifier = session.bundleIdentifier ?: @"";
    MFSmallWindowState originPresentationState = coordinator.state;
    id expectedScene = [session respondsToSelector:@selector(sceneObject)] ?
        session.sceneObject : nil;
    id expectedHandle =
        [session respondsToSelector:@selector(sceneHandleObject)] ?
            session.sceneHandleObject : nil;
    NSString *expectedProcessToken =
        MFSmallWindowSessionProcessToken(session);
    [self recordReportEvent:@"close-immediate-transaction-started"
                    details:@{
        @"reason": reason ?: @"unknown",
        @"bundleIdentifier": bundleIdentifier,
        @"originPresentationState":
            MFSmallWindowStateName(originPresentationState),
        @"manualClosePolicy": @"immediate-scene-background",
        @"legacyParkDelaySeconds": @0,
        @"lifecycleBeforeClose":
            MFApplicationSceneLifecycleSnapshot(expectedScene) ?: @{}
    }
                   terminal:NO];
    BOOL initiallySupersededByLauncher = [reason isEqualToString:
        @"manual-close-superseded-by-launcher"];
    self.routingComponent.keepAliveCloseInFlight = YES;
    self.routingComponent.keepAliveCloseSupersededByLauncher =
        initiallySupersededByLauncher;
    self.context.closeOwnerGeneration += 1;
    NSUInteger generation = self.context.closeOwnerGeneration;
    NSDictionary<NSString *, id> *switcherSnapshot =
        [[MFSceneTaskLifecycleBridge sharedBridge]
            persistSwitcherTaskForSession:session
                                     reason:@"close-before-presenter-release"
                                     policy:
                MFSceneTaskPersistencePolicySnapshotOnly];
    [[MFSceneTaskLifecycleBridge sharedBridge]
        stopProtectingSession:session];
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    MFSmallWindowSessionRecord *record =
        [root.routingComponent.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
    [self preserveCurrentWorkspaceForKeepAliveCloseBundleIdentifier:
        bundleIdentifier record:record];
    [self recordReportEvent:@"close-owner-transition-started"
                    details:@{
        @"reason": reason ?: @"unknown",
        @"bundleIdentifier": bundleIdentifier,
        @"originPresentationState":
            MFSmallWindowStateName(originPresentationState),
        @"underlayRoute": @"preserve-current-workspace",
        @"snapshot": switcherSnapshot ?: @{},
        @"snapshotPolicy": @"snapshot-only",
        @"snapshotIsOwnerEvidence": @NO,
        @"taskProtectionStoppedBeforePresenterRelease": @YES,
        @"clientSurfaceFrozen": @NO,
        @"systemSceneBackgroundTransactionRequired": @YES,
        @"recurringOwnerPollUsed": @NO,
        @"switcherOrderMutationAllowed": @NO
    }
                   terminal:NO];
    [coordinator closePreservingApplicationTaskWithCompletion:^(
        id<MFHostedSceneSession> preservedSession,
        NSError *releaseError
    ) {
        if (self.context.closeOwnerGeneration != generation ||
            self.context.coordinator != coordinator) {
            return;
        }
        [self.context cancelPendingWorkspaceRestorationWithReason:
            @"close-owner-release-completed"];
        // B25: what is still alive after this window closed (SpringBoard log
        // and the root report).
        NSLog(@"[MeiFlow] small-window live-objects stage=after-close bundle=%@ counts=%@ system=%@",
              self.context.bundleIdentifier, MFLiveObjectsSummary(), MFLiveSystemObjectsSummary());
        if (releaseError != nil) {
            MFSmallWindowService *root = self.routerMode ? self : self.router;
            [self.routingComponent.retainedBackgroundTasks removeObjectForKey:
                bundleIdentifier];
            [root.routingComponent.retainedBackgroundTasks removeObjectForKey:
                bundleIdentifier];
            self.context.coordinator = nil;
            [self replacePresenter:nil inContext:self.context];
            self.context.activeHostRevealed = NO;
            self.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
                MFSmallWindowSurfaceOwnerNone,
                MFSmallWindowUnderlayPolicyHome
            );
            self.routingComponent.keepAliveCloseInFlight = NO;
            self.routingComponent.keepAliveCloseSupersededByLauncher = NO;
            self.context.closeOwnerGeneration += 1;
            [self recordReportEvent:
                @"closed-system-background-failed-after-visual-detach-v167"
                            details:@{
                @"reason": reason ?: @"unknown",
                @"releaseError":
                    releaseError.localizedDescription ?: @"",
                @"backgroundTransition":
                    [releaseError.userInfo[@"MFSceneSystemBackgroundTransitionDetails"]
                        isKindOfClass:NSDictionary.class] ?
                        releaseError.userInfo[@"MFSceneSystemBackgroundTransitionDetails"] : @{},
                @"originState":
                    MFSmallWindowStateName(originPresentationState),
                @"visualShellDetachedSynchronously": @YES,
                @"visualRollbackAllowed": @NO,
                @"applicationTaskRetentionClaimed": @NO,
                @"retainedProvenancePublished": @NO,
                @"failClosed": @YES
            }
                           terminal:YES];
            return;
        }

        if (preservedSession != session) {
            self.context.coordinator = nil;
            [self replacePresenter:nil inContext:self.context];
            self.context.activeHostRevealed = NO;
            self.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
                MFSmallWindowSurfaceOwnerNone,
                MFSmallWindowUnderlayPolicyHome
            );
            self.routingComponent.keepAliveCloseInFlight = NO;
            self.routingComponent.keepAliveCloseSupersededByLauncher = NO;
            [self recordReportEvent:
                @"closed-owner-indeterminate-failed-closed"
                            details:@{
                @"reason": reason ?: @"unknown",
                @"expectedSessionToken": MFSmallWindowObjectToken(session),
                @"preservedSessionToken":
                    MFSmallWindowObjectToken(preservedSession),
                @"sameSessionRetained": @NO,
                @"applicationTaskRetentionClaimed": @NO,
                @"failClosed": @YES
            }
                           terminal:YES];
            return;
        }

        id<MFHostedSceneSession> retainedSession = session;
        self.context.coordinator = nil;
        [self replacePresenter:nil inContext:self.context];
        self.context.activeHostRevealed = NO;
        id scene = nil;
        id handle = nil;
        id clientProcess = nil;
        NSDictionary<NSString *, id> *identity = nil;
        BOOL unique = MFResolveUniqueApplicationSceneIdentity(
            bundleIdentifier, &scene, &handle, &clientProcess, &identity);
        NSDictionary<NSString *, id> *lifecycle =
            MFApplicationSceneLifecycleSnapshot(expectedScene);
        NSString *retainedProcessToken =
            MFSmallWindowSessionProcessToken(retainedSession);
        NSString *observedProcessToken = unique ?
            MFSmallWindowObjectToken(clientProcess) : retainedProcessToken;
        MFScenePreservationResult *preservation = [retainedSession respondsToSelector:@selector(preservationResult)] ?
            retainedSession.preservationResult : nil;
        BOOL preservationIdentityExact = [preservation isKindOfClass:MFScenePreservationResult.class] &&
            preservation.scene == expectedScene && preservation.sceneHandle == expectedHandle &&
            expectedProcessToken.length > 0 &&
            [MFSmallWindowObjectToken(preservation.clientProcess) isEqualToString:expectedProcessToken];
        NSDictionary *systemBackground = preservation.diagnosticSnapshot ?: @{};
        BOOL globalIdentityExact = unique && scene == expectedScene &&
            handle == expectedHandle && expectedProcessToken.length > 0 &&
            [MFSmallWindowObjectToken(clientProcess)
                isEqualToString:expectedProcessToken];
        BOOL globalIdentityNotEnumerated = !unique &&
            [identity[@"targetSceneCount"] unsignedIntegerValue] == 0 &&
            [identity[@"handleContractFailureCount"] unsignedIntegerValue] == 0;
        BOOL retainedIdentityExact =
            retainedSession.sceneObject == expectedScene &&
            retainedSession.sceneHandleObject == expectedHandle &&
            expectedProcessToken.length > 0 &&
            [retainedProcessToken isEqualToString:expectedProcessToken];
        BOOL exactIdentity = retainedIdentityExact &&
            (globalIdentityExact || globalIdentityNotEnumerated);
        BOOL systemBackgroundCommitted = preservationIdentityExact && preservation.backgroundCommitted &&
            retainedSession.phase == MFHostedSceneSessionPhaseBackgrounded &&
            [lifecycle[@"foregroundReadable"] boolValue] && ![lifecycle[@"foreground"] boolValue] &&
            [lifecycle[@"backgroundedReadable"] boolValue] && [lifecycle[@"backgrounded"] boolValue] &&
            [lifecycle[@"workspaceFullReleased"] boolValue];
        NSString *currentWorkspaceBundle = nil;
        BOOL workspaceRetained = preservationIdentityExact &&
            preservation.disposition == MFScenePreservationDispositionWorkspaceRetained &&
            MFResolveFrontmostApplication(&currentWorkspaceBundle, NULL) == MFFrontmostApplicationResolutionStateApplication &&
            [currentWorkspaceBundle isEqualToString:bundleIdentifier] &&
            [lifecycle[@"foregroundReadable"] boolValue] && [lifecycle[@"foreground"] boolValue] &&
            [lifecycle[@"backgroundedReadable"] boolValue] && ![lifecycle[@"backgrounded"] boolValue];
        NSDictionary<NSString *, id> *ownerEvidence = @{
            @"identity": identity ?: @{},
            @"lifecycle": lifecycle ?: @{},
            @"exactIdentity": @(exactIdentity),
            @"retainedIdentityExact": @(retainedIdentityExact),
            @"globalIdentityExact": @(globalIdentityExact),
            @"globalIdentityNotEnumerated": @(
                globalIdentityNotEnumerated),
            @"expectedProcessToken": expectedProcessToken ?: @"",
            @"observedProcessToken": observedProcessToken ?: @"",
            @"systemBackground": systemBackground,
            @"systemBackgroundCommitted": @(systemBackgroundCommitted),
            @"preservationIdentityExact": @(preservationIdentityExact),
            @"workspaceRetained": @(workspaceRetained),
            @"recurringOwnerPollUsed": @NO
        };
        if (exactIdentity && (systemBackgroundCommitted || workspaceRetained)) {
            if (systemBackgroundCommitted && bundleIdentifier.length > 0) {
                self.routingComponent.retainedBackgroundTasks[bundleIdentifier] =
                    retainedSession;
            } else {
                [self.routingComponent.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
                [root.routingComponent.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
            }
            self.context.surfaceLeaseGeneration += 1;
            BOOL surfaceClosed = MFSmallWindowSurfaceLeaseClose(
                [self.context surfaceLeasePointer],
                MFSmallWindowSurfaceOwnerMeiFlowFloating,
                self.context.surfaceLeaseGeneration
            );
            BOOL surfaceModelRepaired = NO;
            if (!surfaceClosed) {
                self.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
                    MFSmallWindowSurfaceOwnerNone,
                    MFSmallWindowUnderlayPolicyHome
                );
                surfaceModelRepaired = YES;
            }
            self.context.activeOpenUsesExactExistingScene = NO;
            self.context.workspaceRouteReacquiredDuringFloatingOpen = NO;
            self.context.closeOwnerGeneration += 1;
            BOOL supersededByLauncher =
                self.routingComponent.keepAliveCloseSupersededByLauncher;
            self.routingComponent.keepAliveCloseInFlight = NO;
            self.routingComponent.keepAliveCloseSupersededByLauncher = NO;
            [self recordReportEvent:@"closed-keepalive"
                            details:@{
                @"reason": reason ?: @"unknown",
                @"bundleIdentifier": bundleIdentifier,
                @"snapshot": switcherSnapshot ?: @{},
                @"switcherOrderMutationAllowed": @NO,
                @"sceneBackgroundAuthoritativelyCommitted": @(systemBackgroundCommitted),
                @"workspaceRetained": @(workspaceRetained),
                @"ownerEvidence": ownerEvidence,
                @"ownerRetained": @YES,
                @"supersededByLauncher": @(supersededByLauncher),
                @"ownerObservationCompletedBeforeRouterUnlock": @YES,
                @"ownerObservationBlockingRouter": @NO,
                @"recurringOwnerPollUsed": @NO,
                @"surfaceClosed": @(surfaceClosed),
                @"surfaceModelRepaired": @(surfaceModelRepaired),
                @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                    [self.context surfaceLeasePointer],
                    self.context.surfaceLeaseBundleIdentifier)
            }
                           terminal:YES];
            return;
        }

        MFSmallWindowService *root = self.routerMode ? self : self.router;
        [self.routingComponent.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
        [root.routingComponent.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
        self.context.workspaceFullRetainedSession = nil;
        self.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
            MFSmallWindowSurfaceOwnerNone,
            MFSmallWindowUnderlayPolicyHome
        );
        self.context.activeOpenUsesExactExistingScene = NO;
        self.context.workspaceRouteReacquiredDuringFloatingOpen = NO;
        self.context.closeOwnerGeneration += 1;
        self.routingComponent.keepAliveCloseInFlight = NO;
        self.routingComponent.keepAliveCloseSupersededByLauncher = NO;
        [self recordReportEvent:
            @"closed-keepalive-system-background-rejected-failed-closed"
                        details:@{
            @"reason": reason ?: @"unknown",
            @"bundleIdentifier": bundleIdentifier,
            @"ownerEvidence": ownerEvidence,
            @"snapshot": switcherSnapshot ?: @{},
            @"exactSessionRetained": @NO,
            @"applicationTaskRetentionClaimed": @NO,
            @"retainedProvenancePublished": @NO,
            @"floatingPresenterPresent": @NO,
            @"failClosed": @YES,
            @"fullscreenFallbackAllowed": @NO,
            @"recurringOwnerPollUsed": @NO,
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier)
        }
                       terminal:YES];
    }];
}

- (void)closeActiveWindow {
    [self closeActiveWindowWithReason:@"external-request"];
}

- (void)closeActiveWindowWithReason:(NSString *)reason {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self closeActiveWindowWithReason:reason];
        });
        return;
    }
    if (self.routerMode) {
        // Explicit close/disable also owns dormant intent, even when no record
        // exists yet. Mandatory teardown remains in the separate close queue.
        self.admissionController.pendingRoleRequest = nil;
        [self supersedePendingOpenContinuationsWithReason:
            reason ?: @"external-request"];
        NSArray<MFSmallWindowSessionRecord *> *records =
            self.routingComponent.sessionRegistry.records;
        if (records.count == 0) {
            return;
        }
        BOOL closesAll =
            [reason isEqualToString:@"preference-disabled"];
        if (!closesAll) {
            MFSmallWindowSessionRecord *focused =
                self.routingComponent.sessionRegistry.focusedRecord ?: records.lastObject;
            records = focused == nil ? @[] : @[focused];
        }
        for (MFSmallWindowSessionRecord *record in records) {
            [self enqueueCloseForRecord:record reason:reason];
        }
        if (!self.admissionController.transitionInFlight) {
            [self beginNextPendingRouterClose];
        }
        return;
    }

    [self finishNotificationRequestWithIdentifier:
        self.context.notificationRequestIdentifier
        reason:@"window-close-requested" superseded:NO];
    // Explicit close now owns terminal cleanup for any replaced open failure.
    self.context.pendingWorkspaceRestorationCancellation = nil;
    [self.context cancelPendingWorkspaceRestorationWithReason:
        @"close-active-window"];
    [self cancelAnyBootstrapHandoffWithReason:@"close-active-window"];
    BOOL underlayIssuanceCancelled =
        [self.context.underlayWorkspaceIssuanceGate
            cancelBeforeIssuance];
    if (underlayIssuanceCancelled) {
        self.context.underlayWorkspaceIssuanceGate = nil;
        self.context.bootstrapUnderlayRestoreIssued = NO;
    }
    self.context.underlayHandoffGeneration += 1;
    self.context.ownerResolutionGeneration += 1;
    self.context.ownerResolutionInFlight = NO;
    self.context.surfaceReadinessGeneration += 1;
    MFSmallWindowCoordinator *coordinator = self.context.coordinator;
    if (coordinator == nil) {
        self.context.activeHostRevealed = NO;
        if (self.context.surfaceLease.transferPhase ==
                MFSmallWindowSurfaceTransferPhasePrepared) {
            MFSmallWindowSurfaceLeaseReleaseSource(
                [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        }
        if (self.context.surfaceLease.transferPhase !=
                MFSmallWindowSurfaceTransferPhaseIdle) {
            MFSmallWindowSurfaceLeaseCancelTransfer(
                [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        }
        self.context.expectedDemotionScene = nil;
        self.context.expectedDemotionHandle = nil;
        self.context.expectedDemotionClientProcess = nil;
        // Explicit close cancels an unfinished open as well. Historical
        // underlay recovery belongs to open failure, never to this user intent.
        [self clearBootstrapUnderlayWithReason:
            @"close-without-active-coordinator"];
        if (self.context.openTransaction.isInFlight) {
            [self.context.openTransaction markCancelledWithReason:
                @"close-requested-without-active-coordinator"
                                                atDate:[NSDate date]];
        }
        if (self.context.activeReport != nil) {
            [self recordReportEvent:@"closed"
                            details:@{
                @"reason": reason ?: @"unknown",
                @"closePath": @"without-active-coordinator"
            }
                           terminal:YES];
        } else {
            if (self.context.openTransaction.isTerminal) {
                [self.context.openTransaction resetToIdle];
            }
            [self.routingComponent.launcherController setHiddenForActiveWindow:NO];
            [self.router worker:self didReachTerminalEvent:@"closed"];
        }
        return;
    }
    if (self.context.activeWorkspaceHandoff != nil) {
        MFWorkspaceHandoffTransaction *transaction =
            self.context.activeWorkspaceHandoff;
        [transaction markRolledBackWithReason:
            @"small-window-close-requested"];
        self.context.activeWorkspaceHandoff = nil;
        self.context.workspaceHandoffGeneration += 1;
        if (self.context.surfaceLease.transferPhase !=
                MFSmallWindowSurfaceTransferPhaseIdle) {
            MFSmallWindowSurfaceLeaseCancelTransfer(
                [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        }
        [self recordReportEvent:@"workspace-handoff-cancelled-for-close"
                        details:@{
            @"handoff": [transaction diagnosticSnapshot],
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier)
        }
                       terminal:NO];
    }
    if (coordinator.state == MFSmallWindowStateClosing) {
        return;
    }
    if (coordinator.state == MFSmallWindowStateClosed) {
        self.context.coordinator = nil;
        [self replacePresenter:nil inContext:self.context];
        self.context.activeHostRevealed = NO;
        if (self.context.activeReport != nil) {
            [self recordReportEvent:@"closed"
                            details:@{
                @"reason": reason ?: @"unknown",
                @"closePath": @"coordinator-already-closed"
            }
                           terminal:YES];
        } else {
            if (self.context.openTransaction.isTerminal) {
                [self.context.openTransaction resetToIdle];
            }
            [self.routingComponent.launcherController setHiddenForActiveWindow:NO];
            [self.router worker:self didReachTerminalEvent:@"closed"];
        }
        return;
    }
    [self recordReportEvent:@"closing"
                    details:@{@"reason": reason ?: @"unknown"}
                   terminal:NO];
    BOOL floatingPresentationState =
        coordinator.state == MFSmallWindowStateLightweight ||
        coordinator.state == MFSmallWindowStateMini ||
        coordinator.state == MFSmallWindowStateEdgeHidden;
    // Closing a valid floating owner always means "remove the presentation,
    // retain the App task" regardless of which internal invariant requested
    // fail-close.  A destructive Scene close is allowed only when the owner
    // lease itself is already unknown/non-floating, because only then can the
    // keep-alive contract no longer be proven.
    BOOL keepApplicationTask =
        floatingPresentationState &&
        coordinator.activeSession != nil &&
        MFSmallWindowSurfaceLeaseIsValid(
            [self.context surfaceLeasePointer]) &&
        self.context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseIdle &&
        self.context.surfaceLease.owner ==
            MFSmallWindowSurfaceOwnerMeiFlowFloating;
    if (keepApplicationTask) {
        id<MFHostedSceneSession> session = coordinator.activeSession;
        [self beginKeepAliveCloseForCoordinator:coordinator
                                        session:session
                                         reason:reason];
        return;
    }
    [[MFSceneTaskLifecycleBridge sharedBridge]
        stopProtectingSession:coordinator.activeSession];
    [coordinator closeWithCompletion:^(NSError *error) {
        if (self.context.coordinator != coordinator) {
            return;
        }
        NSLog(@"[MeiFlow] small-window stage=closed error=%@", error);
        BOOL surfaceClosed = NO;
        if (error == nil) {
            if (self.context.surfaceLease.transferPhase !=
                    MFSmallWindowSurfaceTransferPhaseIdle) {
                surfaceClosed = MFSmallWindowSurfaceLeaseCancelTransfer(
                    [self.context surfaceLeasePointer],
                    self.context.surfaceLease.generation
                );
            } else {
                self.context.surfaceLeaseGeneration += 1;
                surfaceClosed = MFSmallWindowSurfaceLeaseClose(
                    [self.context surfaceLeasePointer],
                    MFSmallWindowSurfaceOwnerMeiFlowFloating,
                    self.context.surfaceLeaseGeneration
                );
            }
        }
        [self recordReportEvent:(error == nil ? @"closed" : @"close-failed")
                        details:@{@"reason": reason ?: @"unknown",
                                  @"error": error.localizedDescription ?: @"",
                                  @"surfaceClosed": @(surfaceClosed),
                                  @"surfaceLease":
                                      MFSmallWindowSurfaceLeaseSnapshot(
                                          [self.context surfaceLeasePointer],
                                          self.context.surfaceLeaseBundleIdentifier)}
                       terminal:YES];
        self.context.coordinator = nil;
        [self replacePresenter:nil inContext:self.context];
        self.context.activeHostRevealed = NO;
    }];
}
