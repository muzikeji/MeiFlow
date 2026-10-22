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

    if (![session respondsToSelector:@selector(relinquishFloatingPresenterAfterWorkspaceCommitWithCompletion:)]) {
        [self recordReportEvent:@"fullscreen-handoff-rejected" details:@{
            @"reason": @"workspace-cleanup-session-contract-unavailable",
            @"bundleIdentifier": bundleIdentifier,
            @"workspaceActivationIssued": @NO
        } terminal:NO];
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
        @"liveSourceRetainedUntilWorkspaceAdoption": @YES
    }
                   terminal:NO];

    // Keep the actual native host rendering while it expands. The generic
    // Workspace animation begins underneath only after our live view fills
    // its target canvas; no snapshot or empty full-screen shield is inserted.
    BOOL started = [self.context.presenter animateLiveContentToFullscreenWithCompletion:nil];
    if (started) {
        [self awaitFullscreenVisualForCoordinator:coordinator transaction:transaction
            deadline:[NSDate dateWithTimeIntervalSinceNow:3.0]];
    }
    if (!started) {
        self.context.activeWorkspaceHandoff = nil;
        MFSmallWindowSurfaceLeaseCancelTransfer([self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        [self.router cancelPreparedFullscreenForWorker:self reason:@"fullscreen-live-source-unavailable"];
    }
}

// The hosted App's own status bar preference (UIApplicationSceneClientSettings
// statusBarHidden), read without retaining anything; NO when unreadable.
static BOOL MFHostedSceneClientHidesStatusBar(id<MFHostedSceneSession> session) {
    id scene = [session respondsToSelector:@selector(sceneObject)] ? session.sceneObject : nil;
    id client = MFSceneSessionRuntimeObjectGetter(scene, @"clientSettings");
    if (client == nil ||
        !MFSceneSessionRuntimeHasAnyMethod([client class], NO, @"statusBarHidden", @[@"B16@0:8", @"c16@0:8"])) {
        return NO;
    }
    @try {
        return ((BOOL (*)(id, SEL))objc_msgSend)(client, NSSelectorFromString(@"statusBarHidden"));
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

// The transaction, not a replaceable animation completion, owns continuation.
// Every touch of a latched, uncommitted candidate: the system card is sampled
// so the commit continues its motion (handed over by the composition root).
- (void)sampleFullscreenShrinkCandidateForGesture:(MFFullscreenShrinkGestureRecognizer *)gesture {
    NSString *bundleIdentifier = gesture.latchedBundleIdentifier;
    if (bundleIdentifier.length == 0) return;
    UIView *sourceView = [[MFSceneOwnerHandoffController sharedController]
        systemPresentationViewForBundleIdentifier:bundleIdentifier scene:NULL];
    [[MFFullscreenShrinkTakeover sharedTakeover] sampleSourceCardView:sourceView];
}

// The finger-tracked Full -> Mini progress (handed over by the composition
// root; the first piece of the D9 transition object).
- (void)handleFullscreenShrinkProgressForGesture:(MFFullscreenShrinkGestureRecognizer *)gesture {
    BOOL sameIntent = self.routingComponent.lastFullscreenShrinkRecognizer == gesture &&
        self.routingComponent.lastFullscreenShrinkIntentSequence == gesture.intentSequence;
    if (!sameIntent && self.routingComponent.interactiveShrink != nil) {
        [self.routingComponent.interactiveShrink publishProgress:self.routingComponent.interactiveShrink.progress ended:NO cancelled:YES];
        self.routingComponent.interactiveShrink = nil;
    }
    BOOL begin = gesture.intentCommitted && gesture.latchedBundleIdentifier.length > 0 &&
        (gesture.state == UIGestureRecognizerStateBegan || gesture.state == UIGestureRecognizerStateChanged ||
         gesture.state == UIGestureRecognizerStateEnded) && self.routingComponent.interactiveShrink == nil && !sameIntent;
    if (begin) {
        // UIKit may coalesce Began/Ended in one input turn. The existing
        // root router owns environmental deferral; do not drop its intent here.
        self.routingComponent.lastFullscreenShrinkRecognizer = gesture;
        self.routingComponent.lastFullscreenShrinkIntentSequence = gesture.intentSequence;
        // The takeover already captured the system card for this intent.
        MFSmallWindowInteractiveShrink *interaction = [[MFFullscreenShrinkTakeover sharedTakeover]
            interactionForRecognizer:gesture intentSequence:gesture.intentSequence] ?:
            [MFSmallWindowInteractiveShrink new];
        interaction.bundleIdentifier = gesture.latchedBundleIdentifier;
        CGFloat travel = MAX(1.0, gesture.displayStartPoint.y -
            CGRectGetHeight(gesture.displayBounds) * 0.22);
        interaction.progress = MFSmallWindowInteractiveTrackingProgress(
            -gesture.displayTranslation.y, travel);
        interaction.releaseVelocity = -gesture.displayVelocity.y / travel;
        self.routingComponent.interactiveShrink = interaction;
        [self shrinkFullscreenBundleIdentifier:interaction.bundleIdentifier
            toMiniAnchorSide:gesture.targetSide == MFFullscreenShrinkTargetSideLeft
                ? MFSmallWindowMiniAnchorSideLeft : MFSmallWindowMiniAnchorSideRight];
    }
    MFSmallWindowInteractiveShrink *interaction = self.routingComponent.interactiveShrink;
    if (![interaction.bundleIdentifier isEqualToString:gesture.latchedBundleIdentifier]) return;
    CGFloat travel = MAX(1.0, gesture.displayStartPoint.y -
        CGRectGetHeight(gesture.displayBounds) * 0.22);
    CGFloat interactiveProgress = MFSmallWindowInteractiveTrackingProgress(
        -gesture.displayTranslation.y,
        travel);
    interaction.releaseVelocity = -gesture.displayVelocity.y / travel;
    BOOL ended = gesture.state == UIGestureRecognizerStateEnded;
    BOOL cancelled = gesture.state == UIGestureRecognizerStateCancelled ||
        gesture.state == UIGestureRecognizerStateFailed;
    if (interaction.grabActive) {
        CGPoint finger = CGPointZero, velocity = CGPointZero;
        MFFullscreenShrinkFixedFingerSample(gesture, &finger, &velocity);
        [interaction updateGrabWithFixedFingerPoint:finger fixedVelocity:velocity];
        if (ended || cancelled) {
            [interaction releaseGrabWithFixedVelocity:velocity];
            MFOpenTimelineMark(@"live-release");
        }
        MFVerboseLog(@"[MeiFlow] shrink-trace stage=touch t=%.3f state=%ld finger=(%.1f,%.1f) v=(%.0f,%.0f) travel=%.1f",
              CACurrentMediaTime(), (long)gesture.state, finger.x, finger.y, velocity.x, velocity.y,
              -gesture.displayTranslation.y);
        [[MFFullscreenShrinkTakeover sharedTakeover] refreshReplica];
    }
    [interaction publishProgress:interactiveProgress
        ended:ended
        cancelled:cancelled];
    if (interaction.ended || interaction.cancelled) self.routingComponent.interactiveShrink = nil;
}

- (void)awaitFullscreenVisualForCoordinator:(MFSmallWindowCoordinator *)coordinator
                               transaction:(MFWorkspaceHandoffTransaction *)transaction
                                  deadline:(NSDate *)deadline {
    MFSmallWindowSessionContext *context = self.context;
    MFAsyncOperationValidation operationValidation =
        MFValidateAsyncOperation(
            (__bridge const void *)context,
            (__bridge const void *)self.context,
            context.workspaceHandoffGeneration,
            transaction.generation,
            NSDate.date.timeIntervalSinceReferenceDate,
            deadline.timeIntervalSinceReferenceDate);
    if (context.coordinator != coordinator || context.activeWorkspaceHandoff != transaction ||
        operationValidation.identityMismatch ||
        operationValidation.generationMismatch ||
        transaction.phase != MFWorkspaceHandoffPhasePrepared) return;
    if (operationValidation.expired) {
        [transaction markRolledBackWithReason:@"fullscreen-visual-preparation-timeout"];
        context.activeWorkspaceHandoff = nil;
        MFSmallWindowSurfaceLeaseCancelTransfer([context surfaceLeasePointer], context.surfaceLease.generation);
        [context.presenter restoreLiveLightweightAfterFullscreenFailureWithCompletion:nil];
        // Recovery pose changes may also be interrupted; releasing the prepared
        // global intent must not depend on another animation completion.
        [self.router cancelPreparedFullscreenForWorker:self reason:@"fullscreen-visual-preparation-timeout"];
        return;
    }
    if (context.presenter.fullscreenVisualReady) {
        [self issueFullscreenWorkspaceForCoordinator:coordinator transaction:transaction];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
            [self awaitFullscreenVisualForCoordinator:coordinator transaction:transaction deadline:deadline];
        });
}

- (void)issueFullscreenWorkspaceForCoordinator:(MFSmallWindowCoordinator *)coordinator
                                   transaction:(MFWorkspaceHandoffTransaction *)transaction {
    NSString *bundleIdentifier = coordinator.activeRequest.bundleIdentifier;
    // Workspace takes the App layers before its own canvas has drawn; a still
    // of the fullscreen card covers that gap (no black flash). An App that
    // hides the status bar gets the curtain above SpringBoard's bar too.
    BOOL statusBarHidden = MFHostedSceneClientHidesStatusBar(coordinator.activeSession);
    BOOL curtainRaised = [self.context.presenter raiseFullscreenHandoffCurtainCoveringStatusBar:statusBarHidden];
    NSLog(@"[MeiFlow] small-window fullscreen stage=handoff-curtain-v358 bundle=%@ raised=%d statusBarHidden=%d",
          bundleIdentifier ?: @"", curtainRaised, statusBarHidden);
    [transaction markRequestIssued];
    self.context.workspaceOpenGeneration += 1;
    NSUInteger openGeneration = self.context.workspaceOpenGeneration;
    MFSmallWindowSessionContext *context = self.context;
    MFSmallWindowWorkspaceIssuanceGate *issuanceGate =
        [[MFSmallWindowWorkspaceIssuanceGate alloc]
            initWithGeneration:openGeneration
            reservationIdentifier:transaction.handoffIdentifier];
    context.fullscreenWorkspaceIssuanceGate = issuanceGate;
    self.context.workspaceOpenMethodReturned = NO;
    self.context.workspaceOpenReportedSuccess = NO;
    self.context.workspaceOpenExceptionName = @"";
    __weak typeof(self) weakSelf = self;
    dispatch_async(context.workspaceOpenQueue, ^{
        if (![issuanceGate beginIssuance]) {
            NSLog(@"[MeiFlow] small-window stage=fullscreen-workspace-open-skipped bundle=%@ cancelledBeforeIssuance=1 systemWorkspaceInvoked=0",
                  bundleIdentifier);
            return;
        }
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
                if (self == nil || self.context != context ||
                    context.workspaceOpenGeneration != openGeneration ||
                    context.activeWorkspaceHandoff != transaction ||
                    context.fullscreenWorkspaceIssuanceGate != issuanceGate) {
                    return;
                }
                context.fullscreenWorkspaceIssuanceGate = nil;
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
    __weak MFSmallWindowSessionContext *weakVisualContext = context;
    __weak MFSmallWindowCoordinator *weakVisualCoordinator = coordinator;
    __weak MFWorkspaceHandoffTransaction *weakVisualTransaction = transaction;
    [context.presenter observeFullscreenVisualTransferUntil:NSProcessInfo.processInfo.systemUptime + 15.0
        evaluate:^BOOL {
            __strong typeof(weakSelf) current = weakSelf;
            MFSmallWindowSessionContext *observed = weakVisualContext;
            MFWorkspaceHandoffTransaction *transfer = weakVisualTransaction;
            MFSmallWindowCoordinator *owner = weakVisualCoordinator;
            if (!current || !observed || !owner || !transfer || current.context != observed ||
                observed.coordinator != owner || observed.activeWorkspaceHandoff != transfer ||
                observed.workspaceHandoffGeneration != transfer.generation) return YES;
            return [current yieldFullscreenCanvasWithEvidence:MFWorkspaceVisualHandoffSnapshot(owner.activeSession)
                transaction:transfer reason:@"display-refresh-v353"];
        }];
    [self pollFullscreenOwnerAdoptionForCoordinator:coordinator
                                       transaction:transaction
                                          pollIndex:0];
}

- (BOOL)yieldFullscreenCanvasWithEvidence:(NSDictionary *)visual
                              transaction:(MFWorkspaceHandoffTransaction *)transaction
                                   reason:(NSString *)reason {
    if (self.context.activeWorkspaceHandoff != transaction ||
        self.context.workspaceHandoffGeneration != transaction.generation) return NO;
    NSDictionary *facts = transaction.diagnosticSnapshot;
    if (![facts[@"workspaceRouteObserved"] boolValue] || ![visual[@"targetDrawable"] boolValue] ||
        [visual[@"sourceDrawable"] boolValue] ||
        ![self.context.presenter yieldEmptyFullscreenCanvasToNativeTarget]) return NO;
    [self recordReportEvent:@"fullscreen-empty-source-canvas-yielded-v351"
        details:@{@"visualHandoff":visual,@"handoff":facts,@"trigger":reason ?: @"",
            @"sceneClosed":@NO,@"executionProtectionReleased":@NO} terminal:NO];
    return YES;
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
    NSDictionary *visual=MFWorkspaceVisualHandoffSnapshot(coordinator.activeSession);
    NSDictionary *transactionFacts=[transaction diagnosticSnapshot];
    NSDate *issuedAt=transactionFacts[@"requestIssuedAt"];
    BOOL expired=pollIndex+1>=300 ||
        ([issuedAt isKindOfClass:NSDate.class] && -issuedAt.timeIntervalSinceNow>=15.0);
    [self yieldFullscreenCanvasWithEvidence:visual transaction:transaction reason:@"owner-poll-fallback"];
    BOOL adopted = [transaction consumeCurrentOwnershipObservation];
    if (adopted) {
        id<MFHostedSceneSession> expectedSession = coordinator.activeSession;
        // Native target preparation and its remote content are separate facts.
        // A live independent source must release priority before the prepared
        // native target can bind the same layer. Do not wait in a cycle.
        BOOL visualReleaseReady=[visual[@"targetPrepared"] boolValue] &&
            ([visual[@"targetDrawable"] boolValue] || [visual[@"sourceDrawable"] boolValue]);
        if (!visualReleaseReady && !expired) {
            [transaction deferOwnerAdoptionUntilSurfaceReady];
            [self recordReportEvent:@"fullscreen-owner-adopted-awaiting-surface"
                            details:@{
                @"handoff": [transaction diagnosticSnapshot],
                @"visualHandoff": visual,
                @"readinessSource":@"paired-native-target-and-floating-view-v351",
                @"floatingCleanupMayNotRollback": @NO
            }
                           terminal:NO];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                         (int64_t)(0.05 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                [self pollFullscreenOwnerAdoptionForCoordinator:coordinator
                                                   transaction:transaction
                                                      pollIndex:pollIndex + 1];
            });
            return;
        }
        if (!visualReleaseReady) {
            [self recordReportEvent:@"fullscreen-visual-evidence-deadline-v351"
                details:@{@"visualHandoff":visual,@"ownerConfirmed":@YES,@"visualSuccessClaimed":@NO}
                terminal:NO];
        }
        // The visual preparation gate ran before Workspace issuance. Once
        // the system owns this Scene, relayout cannot delay releasing the
        // obsolete floating presenter or make it eligible for rollback.
        // Ownership may arrive before the serial queue reaches our request.
        // Do not issue a redundant activation after that authoritative fact.
        [self.context.fullscreenWorkspaceIssuanceGate cancelBeforeIssuance];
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
            @"floatingCleanupMayNotRollback": @YES,
            @"visualHandoff":visual,
            @"visualEvidenceTimedOut":@(!visualReleaseReady)
        }
                       terminal:NO];
        [coordinator closeAfterWorkspaceCommitWithCompletion:^(id<MFHostedSceneSession> preservedSession,
                                                                NSError *cleanupError) {
            [[MFSceneTaskLifecycleBridge sharedBridge] stopProtectingSession:expectedSession];
            if (self.context.coordinator != coordinator ||
                self.context.activeWorkspaceHandoff != transaction) {
                return;
            }
            [self logFullscreenTargetAfterRelease:expectedSession
                expectedTarget:visual[@"targetPresenter"] ?: @""
                expectedScene:visual[@"scene"] ?: @""
                handoff:transaction.handoffIdentifier stage:@"immediate-after-native-release"];
            __weak typeof(self) weakProbeSelf=self;
            __weak id<MFHostedSceneSession> weakProbeSession=expectedSession;
            __weak MFSmallWindowSessionContext *weakProbeContext=self.context;
            NSUInteger probeGeneration=transaction.generation;
            NSString *probeTarget=[visual[@"targetPresenter"] copy] ?: @"";
            NSString *probeScene=[visual[@"scene"] copy] ?: @"";
            NSString *probeHandoff=[transaction.handoffIdentifier copy];
            for (NSNumber *delay in @[@0.0,@0.05,@0.20]) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(delay.doubleValue*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
                    __strong typeof(weakProbeSelf) current=weakProbeSelf;
                    id<MFHostedSceneSession> retained=weakProbeSession;
                    if (!current || !retained || current.context!=weakProbeContext ||
                        current.context.workspaceHandoffGeneration!=probeGeneration || current.context.activeWorkspaceHandoff!=nil) return;
                    [current logFullscreenTargetAfterRelease:retained expectedTarget:probeTarget
                        expectedScene:probeScene handoff:probeHandoff
                        stage:[NSString stringWithFormat:@"after-%.0fms",delay.doubleValue*1000.0]];
                });
            }
            [transaction markShellDetached];
            [transaction markCompleted];
            BOOL sameSessionRetained = preservedSession != nil &&
                preservedSession == expectedSession &&
                [preservedSession.bundleIdentifier isEqualToString:
                    self.context.bundleIdentifier];
            if (sameSessionRetained) {
                self.routingComponent.retainedBackgroundTasks[
                    preservedSession.bundleIdentifier] = preservedSession;
            }
            self.context.workspaceFullRetainedSession =
                sameSessionRetained ? preservedSession : nil;
            self.context.activeWorkspaceHandoff = nil;
            self.context.coordinator = nil;
            [self replacePresenter:nil inContext:self.context];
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
                @"visualHandoffAfterRelease":MFWorkspaceVisualHandoffSnapshot(preservedSession),
                @"visualEvidenceTimedOut":@(!visualReleaseReady),
                @"targetFirstFrameProven":@NO,
                @"shellDetached": @YES,
                @"taskProtectionRestored": @NO,
                @"failClosed": @(!sameSessionRetained)
            }
                           terminal:YES];
        }];
        return;
    }
    if (pollIndex == 0 || pollIndex % 10 == 0) {
        NSMutableDictionary *observation=[[transaction diagnosticSnapshot] mutableCopy];
        observation[@"visualHandoff"]=visual;
        [self recordReportEvent:@"fullscreen-owner-observation"
                        details:observation
                       terminal:NO];
    }
    if (expired) {
        // Revoke issuance at the timeout decision, not after delayed cleanup.
        [self.context.fullscreenWorkspaceIssuanceGate cancelBeforeIssuance];
        NSDictionary<NSString *, id> *handoff =
            [transaction diagnosticSnapshot];
        id<MFHostedSceneSession> expectedSession = coordinator.activeSession;
        NSDictionary *sourceReadiness = expectedSession.diagnosticSnapshot[@"presentationReadiness"];
        NSString *frontmost = @"";
        MFFrontmostApplicationResolutionState frontmostState = MFResolveFrontmostApplication(&frontmost, NULL);
        BOOL originalUnderlay = frontmostState == MFFrontmostApplicationResolutionStateHome ||
            (frontmostState == MFFrontmostApplicationResolutionStateApplication &&
             [frontmost isEqualToString:transaction.sourceBundleIdentifier]);
        if ([sourceReadiness[@"ready"] boolValue] && [visual[@"sourceDrawable"] boolValue] && originalUnderlay) {
            [transaction markRolledBackWithReason:@"workspace-not-adopted-source-still-live"];
            MFSmallWindowSurfaceLeaseCancelTransfer([self.context surfaceLeasePointer], self.context.surfaceLease.generation);
            self.context.activeWorkspaceHandoff = nil;
            [self.context.presenter restoreLiveLightweightAfterFullscreenFailureWithCompletion:nil];
            [self.router cancelPreparedFullscreenForWorker:self reason:@"fullscreen-live-source-recovered"];
            [self recordReportEvent:@"fullscreen-handoff-recovery-started" details:@{
                @"handoff": handoff, @"sourceRetained": @YES, @"sourceBackgrounded": @NO,
                @"workspaceMethodReportedSuccess": @(self.context.workspaceOpenReportedSuccess)
            } terminal:NO];
            return;
        }
        [[MFSceneTaskLifecycleBridge sharedBridge] stopProtectingSession:expectedSession];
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
                self.routingComponent.retainedBackgroundTasks[
                    preservedSession.bundleIdentifier] = preservedSession;
            }
            self.context.workspaceFullRetainedSession = nil;
            self.context.activeWorkspaceHandoff = nil;
            self.context.coordinator = nil;
            [self replacePresenter:nil inContext:self.context];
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

- (void)logFullscreenTargetAfterRelease:(id<MFHostedSceneSession>)session
                         expectedTarget:(NSString *)expectedTarget
                          expectedScene:(NSString *)expectedScene
                                handoff:(NSString *)handoff
                                  stage:(NSString *)stage {
    // Read-only follow-ups stop at the next operation; neither native objects
    // nor the Scene execution lease are retained for diagnostic observation.
    @try {
        NSDictionary *visual=MFWorkspaceVisualHandoffSnapshot(session);
        NSDictionary *payload=@{@"handoffIdentifier":handoff ?: @"",@"stage":stage ?: @"",
            @"uptime":@(NSProcessInfo.processInfo.systemUptime),
            @"sameNativeTarget":@(expectedTarget.length>0 && [visual[@"targetPresenter"] isEqual:expectedTarget]),
            @"sameScene":@(expectedScene.length>0 && [visual[@"scene"] isEqual:expectedScene]),
            @"expectedTarget":expectedTarget ?: @"",@"visualHandoff":visual,
            @"targetFirstFrameProven":@NO,@"readOnly":@YES};
        NSData *data=[NSJSONSerialization dataWithJSONObject:payload options:0 error:NULL];
        if (data) NSLog(@"[MeiFlow] fullscreen-postrelease-target-v352 %@",[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]);
    } @catch (NSException *exception) {
        NSLog(@"[MeiFlow] fullscreen-postrelease-target-v352 diagnosticException=%@ businessMutation=0",exception.name);
    }
}
