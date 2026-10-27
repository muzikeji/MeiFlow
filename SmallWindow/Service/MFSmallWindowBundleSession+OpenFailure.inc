- (void)finishOpenTransactionWithFailureReason:(NSString *)reason {
    MFOpenTimelineFlush([@"open-failed:" stringByAppendingString:reason ?: @""]);
    // A failed open never leaves SpringBoard's own card hidden.
    [[MFFullscreenShrinkTakeover sharedTakeover]
        cancelForBundleIdentifier:self.context.bundleIdentifier
                           reason:reason.length > 0 ? reason : @"open-failed"];
    if (self.context.openTransaction.isInFlight) {
        [self.context.openTransaction markFailedWithReason:
            (reason.length > 0 ? reason : @"unknown-open-failure")
                                            atDate:[NSDate date]];
    }
}

- (void)restoreFullscreenAfterFloatingOpenFailureForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                        reason:
        (NSString *)reason
                                                    completion:
        (void (^)(NSDictionary<NSString *, id> *result))completion {
    if (bundleIdentifier.length == 0) {
        if (completion != nil) {
            completion(@{
                @"issued": @NO,
                @"reason": reason ?: @"",
                @"failure": @"missing-bundle-identifier"
            });
        }
        return;
    }
    MFSmallWindowSessionContext *context = self.context;
    [context cancelPendingWorkspaceRestorationWithReason:
        @"restoration-replaced"];
    MFSmallWindowService *root = self.rootService;
    if (root.admissionController.pendingLauncherIntent != nil || root.admissionController.pendingRoleRequest != nil ||
        root.admissionController.pendingOpenRequests.count > 0 || root.admissionController.pendingCloseRequests.count > 0) {
        // New role, close, or open intent may arrive while presenter release is still
        // pending, before this optional restoration has even been scheduled.
        if (completion != nil) {
            completion(@{
                @"issued": @NO,
                @"issuanceBegan": @NO,
                @"issuanceCancelled": @YES,
                @"reportedReturnIsOwnerCompletion": @NO,
                @"reason": reason ?: @"",
                @"failure": @"superseded-by-pending-window-intent"
            });
        }
        return;
    }
    [self recordReportEvent:@"floating-open-rollback-fullscreen-requested"
                    details:@{
        @"bundleIdentifier": bundleIdentifier,
        @"reason": reason ?: @"",
        @"policy": @"flyme-fail-safe-restore-original-fullscreen-task",
        @"createsSecondScene": @NO
    }
                   terminal:NO];
    context.workspaceOpenGeneration += 1;
    NSUInteger rollbackGeneration = context.workspaceOpenGeneration;
    MFSmallWindowWorkspaceIssuanceGate *issuanceGate =
        [[MFSmallWindowWorkspaceIssuanceGate alloc]
            initWithGeneration:rollbackGeneration
            reservationIdentifier:NSUUID.UUID.UUIDString];
    context.pendingWorkspaceRestorationGate = issuanceGate;
    __weak typeof(self) weakSelf = self;
    __weak MFSmallWindowSessionContext *weakContext = context;
    context.pendingWorkspaceRestorationCancellation =
        ^(BOOL issuanceBegan, NSString *failure) {
        __strong typeof(weakSelf) owner = weakSelf;
        MFSmallWindowSessionContext *ownerContext = weakContext;
        if (owner == nil || owner.context != ownerContext ||
            ownerContext.workspaceOpenGeneration != rollbackGeneration) {
            return;
        }
        if (completion != nil) {
            completion(@{
                @"issued": @NO,
                @"issuanceBegan": @(issuanceBegan),
                @"issuanceCancelled": @(!issuanceBegan),
                @"issuanceResultKnown": @(!issuanceBegan),
                @"reportedReturnIsOwnerCompletion": @NO,
                @"reason": reason ?: @"",
                @"failure": failure,
                @"deadlineSeconds": @2.0,
                @"ownerState": @"indeterminate-fail-closed"
            });
        }
    };
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(2.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (context.pendingWorkspaceRestorationGate != issuanceGate) {
            return;
        }
        [context cancelPendingWorkspaceRestorationWithReason:
            @"workspace-open-call-deadline-exceeded"];
    });
    dispatch_async(context.workspaceOpenQueue, ^{
        if (![issuanceGate beginIssuance]) {
            return;
        }
        @autoreleasepool {
            NSDate *startedAt = [NSDate date];
            BOOL issued = NO;
            NSException *caughtException = nil;
            @try {
                issued = MFOpenApplicationWithSystemWorkspace(bundleIdentifier);
            } @catch (NSException *exception) {
                caughtException = exception;
            }
            NSTimeInterval duration = -[startedAt timeIntervalSinceNow];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (self.context != context ||
                    context.pendingWorkspaceRestorationGate != issuanceGate ||
                    context.workspaceOpenGeneration != rollbackGeneration) {
                    NSLog(@"[MeiFlow] small-window stage=late-rollback-workspace-open-return-ignored bundle=%@ duration=%.3f",
                          bundleIdentifier, duration);
                    return;
                }
                context.pendingWorkspaceRestorationGate = nil;
                context.pendingWorkspaceRestorationCancellation = nil;
                context.workspaceOpenGeneration += 1;
                NSDictionary<NSString *, id> *result = @{
                    @"issued": @(issued),
                    @"issuanceBegan": @YES,
                    @"issuanceResultKnown": @YES,
                    @"reportedReturnIsOwnerCompletion": @NO,
                    @"durationSeconds": @(duration),
                    @"reason": reason ?: @"",
                    @"exceptionName": caughtException.name ?: @"",
                    @"exceptionReason": caughtException.reason ?: @""
                };
                if (completion != nil) {
                    completion(result);
                }
            });
        }
    });
}

- (void)abortFloatingOpenForCoordinator:
        (MFSmallWindowCoordinator *)coordinator
                         bundleIdentifier:(NSString *)bundleIdentifier
                                    reason:(NSString *)reason
                                   details:(NSDictionary<NSString *, id> *)details
                         restoreFullscreen:(BOOL)restoreFullscreen {
    [[MFFullscreenShrinkTakeover sharedTakeover]
        cancelForBundleIdentifier:bundleIdentifier
                           reason:reason.length > 0 ? reason : @"floating-open-aborted"];
    BOOL preserveExactApplicationTask =
        self.context.activeOpenUsesExactExistingScene ||
        self.context.workspaceRouteReacquiredDuringFloatingOpen;
    BOOL restoreBootstrapHandoffUnderlay =
        self.context.activeOpenUsesBootstrapHandoff;
    NSString *openRoute = [NSString stringWithUTF8String:
        MFSmallWindowOpenRouteName(self.context.activeOpenRoute)] ?: @"rejected";
    NSLog(@"[MeiFlow] small-window rollback stage=policy-v172 bundle=%@ reason=%@ startedFromTargetFullscreen=%d exactExistingScene=%d openRoute=%@ restoreFullscreen=%d",
          bundleIdentifier ?: @"",
          reason ?: @"unknown",
          self.context.activeRequestStartedFromTargetFullscreen,
          self.context.activeOpenUsesExactExistingScene,
          openRoute,
          restoreFullscreen);
    NSLog(@"[MeiFlow] small-window evidence stage=floating-open-abort-v120 bundle=%@ reason=%@ restoreFullscreen=%d preserveExactTask=%d coordinatorState=%ld hostRevealed=%d refreshAttempted=%d refreshInFlight=%d refreshSucceeded=%d leaseOwner=%ld leaseTarget=%ld leasePhase=%ld leaseGeneration=%lu lastNativeState=%@ businessMutation=0",
          bundleIdentifier ?: @"",
          reason ?: @"unknown",
          restoreFullscreen,
          preserveExactApplicationTask,
          (long)(coordinator == nil ? -1 : coordinator.state),
          self.context.activeHostRevealed,
          self.context.nativeOrientationPresenterRefreshAttempted,
          self.context.nativeOrientationPresenterRefreshInFlight,
          self.context.nativeOrientationPresenterRefreshSucceeded,
          (long)self.context.surfaceLease.owner,
          (long)self.context.surfaceLease.targetOwner,
          (long)self.context.surfaceLease.transferPhase,
          (unsigned long)self.context.surfaceLease.generation,
          self.context.nativeSurfaceEvidenceSignature ?: @"");

    [self finishNotificationRequestWithIdentifier:
        self.context.notificationRequestIdentifier
        reason:reason ?: @"floating-open-aborted" superseded:NO];
    // This abort already owns the required cleanup; an older rollback callback
    // must not recursively finish a replaced transaction.
    self.context.pendingWorkspaceRestorationCancellation = nil;
    [self.context cancelPendingWorkspaceRestorationWithReason:
        @"floating-open-aborted"];
    [self cancelAnyBootstrapHandoffWithReason:
        [NSString stringWithFormat:@"floating-open-abort:%@",
                                   reason ?: @"unknown"]];
    self.context.activeHostRevealed = NO;
    self.context.nativeOrientationPresenterRefreshInFlight = NO;
    self.context.activeOpenUsesSceneSurfaceHandoff = NO;
    self.context.surfaceReadinessGeneration += 1;
    self.context.surfaceReadinessScheduleGeneration += 1;
    self.context.surfaceReadinessStartedAt = nil;
    self.context.stagedHostGeometryReconciled = NO;
    self.context.surfaceTimelineGeneration += 1;
    if (self.context.surfaceLease.transferPhase !=
            MFSmallWindowSurfaceTransferPhaseIdle) {
        MFSmallWindowSurfaceLeaseCancelTransfer(
            [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
    }
    [self finishOpenTransactionWithFailureReason:reason];
    id<MFHostedSceneSession> session = coordinator.activeSession ?:
        self.context.workspaceFullRetainedSession ?:
        [self.routingComponent retainedBackgroundTaskForBundleIdentifier:bundleIdentifier];
    if (session != nil) {
        [[MFSceneTaskLifecycleBridge sharedBridge]
            stopProtectingSession:session];
    }
    void (^finishAbort)(id<MFHostedSceneSession>, NSError *) = ^(
        id<MFHostedSceneSession> preservedSession,
        NSError *closeError
    ) {
        if (coordinator != nil && self.context.coordinator != coordinator) {
            return;
        }
        BOOL exactSessionRetained = preserveExactApplicationTask &&
            session != nil && preservedSession == session &&
            [preservedSession.bundleIdentifier isEqualToString:
                bundleIdentifier];
        if (exactSessionRetained) {
            [self.routingComponent setRetainedBackgroundTask:preservedSession forBundleIdentifier:bundleIdentifier];
            self.context.workspaceFullRetainedSession = preservedSession;
        } else if (preserveExactApplicationTask) {
            [self.routingComponent removeRetainedBackgroundTaskForBundleIdentifier:bundleIdentifier];
            self.context.workspaceFullRetainedSession = nil;
        }
        self.context.coordinator = nil;
        [self replacePresenter:nil inContext:self.context];
        // Initial-Mini is a one-request presentation intent. A failed exact
        // existing-Scene attempt may retain this worker/record for reuse, so
        // never let a later ordinary Launcher request inherit the old role or
        // anchor.
        self.context.pendingInitialPresentation =
            MFSmallWindowInitialPresentationLightweight;
        self.context.pendingMiniAnchorSideValid = NO;
        self.context.activeOpenUsesExactExistingScene = NO;
        self.context.expectedDemotionScene = nil;
        self.context.expectedDemotionHandle = nil;
        self.context.expectedDemotionClientProcess = nil;
        void (^persistTerminal)(NSDictionary<NSString *, id> *) =
            ^(NSDictionary<NSString *, id> *rollback) {
            NSMutableDictionary<NSString *, id> *terminalDetails =
                [details mutableCopy] ?: [NSMutableDictionary dictionary];
            terminalDetails[@"reason"] = reason ?: @"unknown";
            terminalDetails[@"closeError"] =
                closeError.localizedDescription ?: @"";
            terminalDetails[@"rollbackFullscreen"] = rollback ?: @{};
            terminalDetails[@"openRoute"] = openRoute;
            if (preserveExactApplicationTask) {
                // The synchronous Workspace open return is explicitly not an
                // owner-completion signal.  Preserve the exact task object for
                // later owner resolution, but drop this worker/record instead
                // of fabricating a stable WorkspaceFull state.
                self.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
                    MFSmallWindowSurfaceOwnerNone,
                    MFSmallWindowUnderlayPolicyHome
                );
            }
            terminalDetails[@"exactSessionRetained"] =
                @(exactSessionRetained);
            terminalDetails[@"expectedSessionToken"] =
                MFSmallWindowObjectToken(session);
            terminalDetails[@"preservedSessionToken"] =
                MFSmallWindowObjectToken(preservedSession);
            terminalDetails[@"registryWorkerMustBeRemoved"] =
                @(preserveExactApplicationTask);
            terminalDetails[@"surfaceLease"] =
                MFSmallWindowSurfaceLeaseSnapshot(
                    [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier);
            terminalDetails[@"openTransaction"] = [self.context.openTransaction
                diagnosticSnapshotAtDate:[NSDate date]];
            [self clearBootstrapUnderlayWithReason:
                @"floating-open-aborted"];
            [self recordReportEvent:(preserveExactApplicationTask ?
                @"floating-open-aborted-owner-indeterminate-failed-closed" :
                @"floating-open-aborted")
                            details:[terminalDetails copy]
                           terminal:YES];
            self.context.workspaceRouteReacquiredDuringFloatingOpen = NO;
        };
        if (restoreFullscreen) {
            [self restoreFullscreenAfterFloatingOpenFailureForBundleIdentifier:
                bundleIdentifier
                                                                   reason:reason
                                                               completion:
                persistTerminal];
        } else if (restoreBootstrapHandoffUnderlay) {
            [self restoreExpectedUnderlayAfterBootstrapFailureForBundleIdentifier:
                    bundleIdentifier
                                                       completion:
                ^(BOOL issued, NSDictionary<NSString *, id> *underlay) {
                persistTerminal(@{
                    @"issued": @(issued),
                    @"reason": @"bootstrap-handoff-underlay-restore",
                    @"route": @"expected-underlay",
                    @"details": underlay ?: @{}
                });
            }];
        } else {
            persistTerminal(@{
                @"issued": @NO,
                @"reason": @"workspace-already-authoritative-or-not-required"
            });
        }
    };
    if (coordinator == nil || coordinator.state == MFSmallWindowStateClosed) {
        finishAbort(preserveExactApplicationTask ? session : nil, nil);
        return;
    }
    if (preserveExactApplicationTask) {
        [coordinator closeAfterWorkspaceCommitWithCompletion:^(
            id<MFHostedSceneSession> preservedSession,
            NSError *error
        ) {
            finishAbort(preservedSession, error);
        }];
    } else {
        [coordinator closeWithCompletion:^(NSError *error) {
            finishAbort(nil, error);
        }];
    }
}
