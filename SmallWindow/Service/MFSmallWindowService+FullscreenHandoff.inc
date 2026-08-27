- (void)enterFullscreen {
    MFSmallWindowState presentationState = self.context.coordinator.state;
    BOOL floatingPresentationState =
        presentationState == MFSmallWindowStateLightweight;
    if (!floatingPresentationState ||
        !MFSystemWorkspaceOpenContractAvailable() ||
        self.context.activeWorkspaceHandoff != nil ||
        self.context.surfaceLease.owner !=
            MFSmallWindowSurfaceOwnerMeiFlowFloating ||
        self.context.surfaceLease.transferPhase !=
            MFSmallWindowSurfaceTransferPhaseIdle) {
        NSLog(@"[MeiFlow] small-window action=fullscreen-skip state=%lu contract=%@",
              (unsigned long)self.context.coordinator.state,
              MFSystemWorkspaceOpenContractAvailable() ? @"available" : @"unavailable");
        [self recordReportEvent:@"fullscreen-handoff-rejected"
                        details:@{
            @"reason": @"surface-lease-or-workspace-precondition-failed",
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
            @"workspaceContract": @(
                MFSystemWorkspaceOpenContractAvailable())
        }
                       terminal:NO];
        return;
    }
    MFSmallWindowCoordinator *coordinator = self.context.coordinator;
    id<MFHostedSceneSession> session = coordinator.activeSession;
    NSString *bundleIdentifier = coordinator.activeRequest.bundleIdentifier;
    id scene = [session respondsToSelector:@selector(sceneObject)] ?
        session.sceneObject : nil;
    id handle = [session respondsToSelector:@selector(sceneHandleObject)] ?
        session.sceneHandleObject : nil;
    NSString *sceneIdentifier =
        [session respondsToSelector:@selector(sceneIdentifierValue)] ?
            session.sceneIdentifierValue : @"";
    if (session == nil || bundleIdentifier.length == 0 || scene == nil ||
        handle == nil || sceneIdentifier.length == 0) {
        [self recordReportEvent:@"fullscreen-handoff-rejected"
                        details:@{
            @"reason": @"missing-authoritative-session-identity",
            @"bundleIdentifier": bundleIdentifier ?: @"",
            @"sceneIdentifier": sceneIdentifier ?: @"",
            @"hasScene": @(scene != nil),
            @"hasHandle": @(handle != nil)
        }
                       terminal:NO];
        return;
    }

    NSError *targetPreparationError = nil;
    if (![self.router prepareTargetForFullscreenWorker:self
                                                   error:&targetPreparationError]) {
        [self recordReportEvent:@"fullscreen-handoff-rejected"
                        details:@{
            @"reason": @"target-fullscreen-precondition-failed",
            @"error": targetPreparationError.localizedDescription ?: @""
        }
                       terminal:NO];
        return;
    }

    self.context.surfaceLeaseGeneration += 1;
    BOOL leasePrepared = MFSmallWindowSurfaceLeaseBeginTransfer(
        [self.context surfaceLeasePointer],
        MFSmallWindowSurfaceOwnerWorkspaceFull,
        // Once B becomes the only fullscreen foreground task, Flyme's next
        // full -> floating demotion exposes Home rather than resurrecting A.
        MFSmallWindowUnderlayPolicyHome,
        self.context.surfaceLeaseGeneration
    );
    if (!leasePrepared) {
        [self recordReportEvent:@"fullscreen-surface-lease-prepare-failed"
                        details:@{
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier)
        }
                       terminal:NO];
        [self.router cancelPreparedFullscreenForWorker:self
                                                reason:@"fullscreen-lease-prepare-failed"];
        return;
    }

    NSError *freezeError = nil;
    BOOL frozen = [self.context.presenter
        freezeClientSurfaceWithReason:@"small-to-full-owner-handoff"
                                error:&freezeError];
    if (!frozen) {
        MFSmallWindowSurfaceLeaseCancelTransfer(
            [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        [self recordReportEvent:@"fullscreen-handoff-rejected"
                        details:@{
            @"reason": @"last-live-frame-freeze-failed",
            @"error": freezeError.localizedDescription ?: @"",
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier)
        }
                       terminal:NO];
        [self.router cancelPreparedFullscreenForWorker:self
                                                reason:@"fullscreen-target-freeze-failed"];
        return;
    }

    self.context.workspaceHandoffGeneration += 1;
    NSUInteger generation = self.context.workspaceHandoffGeneration;
    MFWorkspaceHandoffTransaction *transaction =
        [[MFWorkspaceHandoffTransaction alloc]
            initWithGeneration:generation
                     direction:
                MFWorkspaceHandoffDirectionSmallWindowToFullscreen
         sourceBundleIdentifier:
            self.context.activeRequestWorkspaceSourceBundleIdentifier ?: @""
         targetBundleIdentifier:bundleIdentifier
         expectedSceneIdentifier:sceneIdentifier
                   expectedScene:scene
                  expectedHandle:handle];
    self.context.activeWorkspaceHandoff = transaction;
    [self recordReportEvent:@"fullscreen-handoff-prepared"
                    details:@{
        @"handoff": [transaction diagnosticSnapshot],
        @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
            [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
        @"openRunsOffSpringBoardMainThread": @YES,
        @"lastLiveFrameFrozenUntilWorkspaceAdoption": @YES
    }
                   terminal:NO];

    // Keep the Flyme shell at its original frame and fully interactive while
    // SpringBoard adopts the same Scene.  Preparing a full-screen overlay
    // before owner adoption was the deterministic multi-second touch blocker.
    // The task bridge protection is suspended for this generation so its
    // background-pruning hooks cannot fight the Workspace's own adoption
    // transaction. The LS call is made off SpringBoard's main thread; calling
    // it synchronously on main caused the measured ~10 second self-block.
    [[MFSceneTaskLifecycleBridge sharedBridge]
        stopProtectingSession:session];
    [self recordReportEvent:@"handoff-task-protection-suspended"
                    details:@{
        @"handoff": [transaction diagnosticSnapshot],
        @"reason": @"allow-system-workspace-owner-transition"
    }
                   terminal:NO];
    [transaction markRequestIssued];
    self.context.workspaceOpenGeneration += 1;
    NSUInteger openGeneration = self.context.workspaceOpenGeneration;
    self.context.workspaceOpenMethodReturned = NO;
    self.context.workspaceOpenReportedSuccess = NO;
    self.context.workspaceOpenExceptionName = @"";
    __weak typeof(self) weakSelf = self;
    dispatch_async(self.context.workspaceOpenQueue, ^{
        @autoreleasepool {
            NSDate *startedAt = [NSDate date];
            __block BOOL reportedReturnValue = NO;
            __block NSException *handoffException = nil;
            @try {
                reportedReturnValue = MFOpenApplicationWithSystemWorkspace(
                    bundleIdentifier
                );
            } @catch (NSException *exception) {
                handoffException = exception;
            }
            NSTimeInterval duration = -[startedAt timeIntervalSinceNow];
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (self == nil ||
                    self.context.workspaceOpenGeneration != openGeneration ||
                    self.context.activeWorkspaceHandoff != transaction) {
                    return;
                }
                self.context.workspaceOpenMethodReturned = YES;
                self.context.workspaceOpenReportedSuccess = reportedReturnValue;
                self.context.workspaceOpenExceptionName =
                    handoffException.name ?: @"";
                [transaction markRequestMethodReturned];
                NSDictionary<NSString *, id> *handoff =
                    [transaction diagnosticSnapshot];
                [self recordReportEvent:(handoffException == nil ?
                    @"fullscreen-open-method-returned" :
                    @"fullscreen-owner-handoff-exception")
                                details:@{
                    @"handoff": handoff,
                    @"handoffOrder":
                        @"observe-workspace-owner-commit-then-irrevocably-clean-floating",
                    @"openCallRanOnSpringBoardMainThread": @NO,
                    @"openCallDurationSeconds": @(duration),
                    @"reportedReturnValue": @(reportedReturnValue),
                    @"methodReturnIsCompletion": @NO,
                    @"exceptionName": handoffException.name ?: @"",
                    @"exceptionReason": handoffException.reason ?: @""
                }
                               terminal:NO];
                // A synchronous method return is not an owner-completion
                // signal. Route/front-display callbacks may arrive later, so
                // only the generation-bound 15 second observer may decide
                // whether retaining Floating is still safe.
            });
        }
    });
    [self pollFullscreenOwnerAdoptionForCoordinator:coordinator
                                       transaction:transaction
                                          pollIndex:0];
}

- (void)pollFullscreenOwnerAdoptionForCoordinator:
        (MFSmallWindowCoordinator *)coordinator
                                      transaction:
        (MFWorkspaceHandoffTransaction *)transaction
                                         pollIndex:(NSUInteger)pollIndex {
    if (self.context.coordinator != coordinator ||
        self.context.activeWorkspaceHandoff != transaction ||
        transaction.generation != self.context.workspaceHandoffGeneration) {
        return;
    }
    BOOL adopted = [transaction consumeCurrentOwnershipObservation];
    if (adopted) {
        BOOL released = MFSmallWindowSurfaceLeaseReleaseSource(
            [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        BOOL committed = released && MFSmallWindowSurfaceLeaseCommitTarget(
            [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        if (!committed) {
            // The external owner observation is authoritative for this
            // generation.  Repair the diagnostic model toward WorkspaceFull;
            // never reactivate the already-obsolete floating owner.
            self.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
                MFSmallWindowSurfaceOwnerWorkspaceFull,
                MFSmallWindowUnderlayPolicyHome
            );
        }
        [self recordReportEvent:@"workspace-full-surface-owner-committed"
                        details:@{
            @"handoff": [transaction diagnosticSnapshot],
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
            @"modelCommitRequiredRepair": @(!committed),
            @"floatingCleanupMayNotRollback": @YES
        }
                       terminal:NO];
        id<MFHostedSceneSession> expectedSession = coordinator.activeSession;
        [coordinator closeAfterWorkspaceCommitWithCompletion:^(id<MFHostedSceneSession> preservedSession,
                                                                NSError *cleanupError) {
            if (self.context.coordinator != coordinator ||
                self.context.activeWorkspaceHandoff != transaction) {
                return;
            }
            [transaction markShellDetached];
            [transaction markCompleted];
            BOOL sameSessionRetained = preservedSession != nil &&
                preservedSession == expectedSession &&
                [preservedSession.bundleIdentifier isEqualToString:
                    self.context.bundleIdentifier];
            if (sameSessionRetained) {
                self.retainedBackgroundTasks[
                    preservedSession.bundleIdentifier] = preservedSession;
            }
            self.context.workspaceFullRetainedSession =
                sameSessionRetained ? preservedSession : nil;
            self.context.activeWorkspaceHandoff = nil;
            self.context.coordinator = nil;
            self.context.presenter = nil;
            self.context.activeOpenUsesExactExistingScene = NO;
            [self recordReportEvent:(sameSessionRetained ?
                @"fullscreen-handoff-completed" :
                @"fullscreen-handoff-indeterminate-failed-closed")
                            details:@{
                @"handoff": [transaction diagnosticSnapshot],
                @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                    [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
                @"sameSessionRetained": @(sameSessionRetained),
                @"expectedSessionToken":
                    MFSmallWindowObjectToken(expectedSession),
                @"preservedSessionToken":
                    MFSmallWindowObjectToken(preservedSession),
                @"cleanupError": cleanupError.localizedDescription ?: @"",
                @"cleanupErrorDidNotReactivateFloating": @YES,
                @"shellDetached": @YES,
                @"taskProtectionRestored": @NO,
                @"failClosed": @(!sameSessionRetained)
            }
                           terminal:YES];
        }];
        return;
    }
    if (pollIndex == 0 || pollIndex % 10 == 0) {
        [self recordReportEvent:@"fullscreen-owner-observation"
                        details:[transaction diagnosticSnapshot]
                       terminal:NO];
    }
    if (pollIndex + 1 >= 300) {
        NSDictionary<NSString *, id> *handoff =
            [transaction diagnosticSnapshot];
        id<MFHostedSceneSession> expectedSession = coordinator.activeSession;
        [transaction markRolledBackWithReason:
            @"owner-adoption-indeterminate-fail-closed"];
        MFSmallWindowSurfaceLeaseReleaseSource(
            [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        MFSmallWindowSurfaceLeaseCancelTransfer(
            [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        [coordinator closeAfterWorkspaceCommitWithCompletion:^(id<MFHostedSceneSession> preservedSession,
                                                                NSError *cleanupError) {
            if (self.context.coordinator != coordinator) {
                return;
            }
            BOOL sameSessionRetained = preservedSession != nil &&
                preservedSession == expectedSession &&
                [preservedSession.bundleIdentifier isEqualToString:
                    self.context.bundleIdentifier];
            if (sameSessionRetained) {
                self.retainedBackgroundTasks[
                    preservedSession.bundleIdentifier] = preservedSession;
            }
            self.context.workspaceFullRetainedSession = nil;
            self.context.activeWorkspaceHandoff = nil;
            self.context.coordinator = nil;
            self.context.presenter = nil;
            [self recordReportEvent:
                @"fullscreen-handoff-indeterminate-failed-closed"
                            details:@{
                @"timeoutSeconds": @15.0,
                @"handoff": handoff,
                @"workspaceOpenMethodReturned": @(
                    self.context.workspaceOpenMethodReturned),
                @"workspaceOpenReportedSuccess": @(
                    self.context.workspaceOpenReportedSuccess),
                @"workspaceOpenExceptionName":
                    self.context.workspaceOpenExceptionName ?: @"",
                @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                    [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
                @"cleanupError": cleanupError.localizedDescription ?: @"",
                @"sameSessionRetained": @(sameSessionRetained),
                @"expectedSessionToken":
                    MFSmallWindowObjectToken(expectedSession),
                @"preservedSessionToken":
                    MFSmallWindowObjectToken(preservedSession),
                @"floatingPresenterReactivateAttempted": @NO,
                @"taskProtectionRestored": @NO
            }
                           terminal:YES];
        }];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(0.05 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self pollFullscreenOwnerAdoptionForCoordinator:coordinator
                                           transaction:transaction
                                              pollIndex:pollIndex + 1];
    });
}
