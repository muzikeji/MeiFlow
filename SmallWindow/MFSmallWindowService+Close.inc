- (void)requestUnderlayRestorationForKeepAliveCloseBundleIdentifier:
        (NSString *)bundleIdentifier
                                                            record:
        (MFSmallWindowSessionRecord *)record {
    NSString *underlayBundleIdentifier =
        record.underlayBundleIdentifier ?: @"";
    BOOL homeUnderlay = underlayBundleIdentifier.length == 0 ||
        [underlayBundleIdentifier isEqualToString:
            @"com.apple.springboard"] ||
        [underlayBundleIdentifier isEqualToString:bundleIdentifier];
    if (homeUnderlay) {
        NSDictionary<NSString *, id> *underlayDetails = nil;
        __weak typeof(self) weakSelf = self;
        BOOL issued = MFReturnToHomeScreenWithCompletion(^{
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (self == nil || !self.keepAliveCloseInFlight) {
                    return;
                }
                [self recordReportEvent:
                    @"close-underlay-restoration-completed"
                                  details:@{
                    @"route": @"home",
                    @"frontmostBundleIdentifier":
                        MFFrontmostApplicationBundleIdentifier() ?: @"",
                    @"completionIsOwnerEvidence": @NO
                }
                                 terminal:NO];
            });
        }, &underlayDetails);
        [self recordReportEvent:@"close-underlay-restoration-requested"
                        details:@{
            @"route": @"home",
            @"issued": @(issued),
            @"underlayBundleIdentifier": underlayBundleIdentifier,
            @"details": underlayDetails ?: @{},
            @"requestIsOwnerEvidence": @NO,
            @"requestedBeforePresenterRelease": @YES
        }
                       terminal:NO];
        return;
    }

    dispatch_async(self.context.workspaceOpenQueue, ^{
        BOOL issued = MFOpenApplicationWithSystemWorkspace(
            underlayBundleIdentifier
        );
        dispatch_async(dispatch_get_main_queue(), ^{
            [self recordReportEvent:
                @"close-underlay-restoration-requested"
                              details:@{
                @"route": @"application",
                @"issued": @(issued),
                @"underlayBundleIdentifier": underlayBundleIdentifier,
                @"requestIsOwnerEvidence": @NO,
                @"requestedBeforePresenterRelease": @YES
            }
                             terminal:NO];
        });
    });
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
    self.keepAliveCloseInFlight = YES;
    self.keepAliveCloseSupersededByLauncher =
        initiallySupersededByLauncher;
    self.context.closeOwnerGeneration += 1;
    NSUInteger generation = self.context.closeOwnerGeneration;
    NSDictionary<NSString *, id> *switcherSnapshot =
        [[MFSmallWindowTaskBridge sharedBridge]
            persistSwitcherTaskForSession:session
                                     reason:@"close-before-presenter-release"
                                     policy:
                MFSmallWindowTaskPersistencePolicySnapshotOnly];
    [[MFSmallWindowTaskBridge sharedBridge]
        stopProtectingSession:session];
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    MFSmallWindowSessionRecord *record =
        [root.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
    [self requestUnderlayRestorationForKeepAliveCloseBundleIdentifier:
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
        if (releaseError != nil) {
            [self recordReportEvent:@"close-floating-presenter-release-failed"
                            details:@{
                @"reason": reason ?: @"unknown",
                @"error": releaseError.localizedDescription ?: @"",
                @"originState":
                    MFSmallWindowStateName(originPresentationState),
                @"snapshot": switcherSnapshot ?: @{},
                @"fullscreenFallbackAllowed": @NO
            }
                           terminal:NO];
            MFSmallWindowSessionRecord *record =
                [self.router.sessionRegistry recordForBundleIdentifier:
                    bundleIdentifier];
            // The outside-dismiss control is intentionally hidden while the
            // close owns input.  A keep-alive rollback must rebuild every
            // Lightweight interaction region before it can be called stable.
            [self.context.presenter reconcileInteractionOwnership];
            MFSmallWindowSessionPresentation expectedPresentation =
                MFSmallWindowPresentationForCoordinatorState(
                    originPresentationState);
            BOOL originalRecordTransition = record.isTransitionInFlight;
            BOOL originalContextTransition =
                self.context.isTransitionInFlight;
            if (record != nil && record.sessionContext == self.context) {
                record.transitionInFlight = NO;
                self.context.transitionInFlight = NO;
            }
            NSDictionary<NSString *, id> *retainedContract = nil;
            NSError *retainedContractError = nil;
            BOOL presentationStillStable =
                expectedPresentation !=
                    MFSmallWindowSessionPresentationNone &&
                [self.router validateFloatingContractForWorker:self
                    expectedPresentation:expectedPresentation
                         requireSettled:YES
                             diagnostics:&retainedContract
                                    error:&retainedContractError];
            if (presentationStillStable) {
                self.keepAliveCloseInFlight = NO;
                self.keepAliveCloseSupersededByLauncher = NO;
                [[MFSmallWindowTaskBridge sharedBridge]
                    beginProtectingSession:session];
                self.context.closeOwnerGeneration += 1;
                [self recordReportEvent:
                    @"close-failed-presentation-retained"
                                details:@{
                    @"reason": reason ?: @"unknown",
                    @"error": releaseError.localizedDescription ?: @"",
                    @"originState":
                        MFSmallWindowStateName(originPresentationState),
                    @"sameSessionRetained": @YES,
                    @"taskProtectionRestored": @YES,
                    @"contract": retainedContract ?: @{},
                    @"fullscreenFallbackAllowed": @NO
                }
                               terminal:NO];
                // This failure ends only the router close transaction; the
                // exact live presentation remains valid and its report stays
                // open for a later retry.
                [self.router worker:self didReachTerminalEvent:
                    @"close-failed-presentation-retained"];
                return;
            }

            record.transitionInFlight = originalRecordTransition;
            self.context.transitionInFlight = originalContextTransition;
            [self recordReportEvent:
                @"close-failed-presentation-invalid-fail-closed"
                            details:@{
                @"reason": reason ?: @"unknown",
                @"error": releaseError.localizedDescription ?: @"",
                @"originState":
                    MFSmallWindowStateName(originPresentationState),
                @"contractError":
                    retainedContractError.localizedDescription ?: @"",
                @"contract": retainedContract ?: @{},
                @"taskProtectionRestored": @NO,
                @"failClosed": @YES
            }
                           terminal:NO];
            self.context.closeOwnerGeneration += 1;
            [coordinator closeWithCompletion:^(NSError *cleanupError) {
                if (self.context.coordinator != coordinator) {
                    return;
                }
                self.context.coordinator = nil;
                self.context.presenter = nil;
                self.context.activeHostRevealed = NO;
                self.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
                    MFSmallWindowSurfaceOwnerNone,
                    MFSmallWindowUnderlayPolicyHome
                );
                self.keepAliveCloseInFlight = NO;
                self.keepAliveCloseSupersededByLauncher = NO;
                [self recordReportEvent:
                    @"closed-owner-indeterminate-failed-closed"
                                details:@{
                    @"reason": reason ?: @"unknown",
                    @"releaseError":
                        releaseError.localizedDescription ?: @"",
                    @"cleanupError":
                        cleanupError.localizedDescription ?: @"",
                    @"presentationWasInvalid": @YES,
                    @"applicationTaskRetentionClaimed": @NO,
                    @"failClosed": @YES
                }
                               terminal:YES];
            }];
            return;
        }

        if (preservedSession != session) {
            self.context.coordinator = nil;
            self.context.presenter = nil;
            self.context.activeHostRevealed = NO;
            self.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
                MFSmallWindowSurfaceOwnerNone,
                MFSmallWindowUnderlayPolicyHome
            );
            self.keepAliveCloseInFlight = NO;
            self.keepAliveCloseSupersededByLauncher = NO;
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
        self.context.presenter = nil;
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
        NSDictionary<NSString *, id> *sessionSnapshot =
            [retainedSession respondsToSelector:
                @selector(diagnosticSnapshot)] ?
                retainedSession.diagnosticSnapshot : @{};
        NSDictionary<NSString *, id> *hostDetails =
            [sessionSnapshot[@"hostDetails"]
                isKindOfClass:NSDictionary.class] ?
                sessionSnapshot[@"hostDetails"] : @{};
        NSDictionary<NSString *, id> *systemBackground =
            [hostDetails[@"keepAliveSystemBackground"]
                isKindOfClass:NSDictionary.class] ?
                hostDetails[@"keepAliveSystemBackground"] : @{};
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
        BOOL systemBackgroundCommitted =
            [systemBackground[@"systemBackgroundReadback"] boolValue] &&
            [systemBackground[@"systemLifecycleReadback"] boolValue] &&
            [systemBackground[@"exactIdentityPreserved"] boolValue] &&
            [lifecycle[@"workspaceFullReleased"] boolValue];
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
            @"recurringOwnerPollUsed": @NO
        };
        if (exactIdentity && systemBackgroundCommitted) {
            if (bundleIdentifier.length > 0) {
                self.retainedBackgroundTasks[bundleIdentifier] =
                    retainedSession;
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
                self.keepAliveCloseSupersededByLauncher;
            self.keepAliveCloseInFlight = NO;
            self.keepAliveCloseSupersededByLauncher = NO;
            [self recordReportEvent:@"closed-keepalive"
                            details:@{
                @"reason": reason ?: @"unknown",
                @"bundleIdentifier": bundleIdentifier,
                @"snapshot": switcherSnapshot ?: @{},
                @"switcherOrderMutationAllowed": @NO,
                @"sceneBackgroundAuthoritativelyCommitted": @YES,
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
        [self.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
        [root.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
        self.context.workspaceFullRetainedSession = nil;
        self.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
            MFSmallWindowSurfaceOwnerNone,
            MFSmallWindowUnderlayPolicyHome
        );
        self.context.activeOpenUsesExactExistingScene = NO;
        self.context.workspaceRouteReacquiredDuringFloatingOpen = NO;
        self.context.closeOwnerGeneration += 1;
        self.keepAliveCloseInFlight = NO;
        self.keepAliveCloseSupersededByLauncher = NO;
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
        NSArray<MFSmallWindowSessionRecord *> *records =
            self.sessionRegistry.records;
        if (records.count == 0) {
            return;
        }
        BOOL closesAll =
            [reason isEqualToString:@"preference-disabled"];
        if (!closesAll) {
            MFSmallWindowSessionRecord *focused =
                self.sessionRegistry.focusedRecord ?: records.lastObject;
            records = focused == nil ? @[] : @[focused];
        }
        for (MFSmallWindowSessionRecord *record in records) {
            [self.pendingCloseRequests addObject:@{
                @"bundleIdentifier": record.bundleIdentifier,
                @"reason": reason ?: @"external-request"
            }];
        }
        if (!self.routerTransitionInFlight) {
            [self beginNextPendingRouterClose];
        }
        return;
    }
    [self hideStartupCover];
    self.context.ownerResolutionGeneration += 1;
    self.context.ownerResolutionInFlight = NO;
    self.context.surfaceReadinessGeneration += 1;
    MFSmallWindowCoordinator *coordinator = self.context.coordinator;
    if (coordinator == nil) {
        self.context.activeHostRevealed = NO;
        self.context.homeUnderlayGeneration += 1;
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
            [self.launcherController setHiddenForActiveWindow:NO];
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
        self.context.presenter = nil;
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
            [self.launcherController setHiddenForActiveWindow:NO];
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
    [[MFSmallWindowTaskBridge sharedBridge]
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
        self.context.presenter = nil;
        self.context.activeHostRevealed = NO;
    }];
}
