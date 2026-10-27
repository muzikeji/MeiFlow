- (void)invalidateWorkerForDestroyedScene:(MFSmallWindowService *)worker
                               sceneHandle:(id)sceneHandle
                                     scene:(id)scene {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self invalidateWorkerForDestroyedScene:worker
                                        sceneHandle:sceneHandle
                                              scene:scene];
        });
        return;
    }
    if (!self.isRootService || worker == nil || worker.context == nil) {
        return;
    }
    MFSmallWindowSessionContext *context = worker.context;
    NSString *bundleIdentifier = context.bundleIdentifier;
    MFSmallWindowSessionRecord *record =
        [self.routingComponent.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
    if (record == nil || record.sessionContext != context ||
        [self.routingComponent bundleSessionForBundleIdentifier:bundleIdentifier] != worker) {
        return;
    }
    if (context.sceneDestructionInvalidated) return;
    context.sceneDestructionInvalidated = YES;
    // Claim the permanent loss before recovery or notification callbacks can
    // reenter routing. Repeated destruction must wait for this same cleanup.
    record.transitionInFlight = YES;
    context.transitionInFlight = YES;
    NSIndexSet *pendingDestroyedIndexes =
        [self.lockRecovery.pendingWitnesses
            indexesOfObjectsPassingTest:
                ^BOOL(MFSmallWindowLockRecoveryWitness *witness,
                      NSUInteger index,
                      BOOL *stop) {
        (void)index;
        (void)stop;
        return witness.worker == worker;
    }];
    if (pendingDestroyedIndexes.count > 0) {
        [self.lockRecovery.pendingWitnesses
            removeObjectsAtIndexes:pendingDestroyedIndexes];
    }
    if (self.lockRecovery.witnessWorker.bundleSession == worker) {
        self.lockRecovery.inFlight = NO;
        self.lockRecovery.visualFreezeActive = NO;
        self.lockRecovery.visualFreezeSequence = 0;
        [self.lockRecovery clearLockStateRecoveryWitness];
        if (MFResolveSystemLockState(NULL) ==
                MFSystemLockStateResolutionUnlocked) {
            [self.lockRecovery advanceToNextLockStateRecoveryWitnessForSequence:
                self.lockRecovery.diagnosticSequence];
        }
    }

    // This exact Scene no longer exists. Delayed teardown must not leave a
    // cancellable navigation or successful late result attached to it.
    [self finishNotificationRequestWithIdentifier:context.notificationRequestIdentifier
        reason:@"exact-scene-destroyed" superseded:NO];
    (void)[worker.workerComponent advanceCallbackGeneration];
    context.surfaceReadinessGeneration += 1;
    context.surfaceTimelineGeneration += 1;
    context.ownerResolutionGeneration += 1;
    context.underlayHandoffGeneration += 1;
    context.workspaceHandoffGeneration += 1;
    context.closeOwnerGeneration += 1;
    context.ownerResolutionInFlight = NO;
    if (context.activeWorkspaceHandoff != nil) {
        [context.activeWorkspaceHandoff markRolledBackWithReason:
            @"exact-scene-destroyed"];
        context.activeWorkspaceHandoff = nil;
    }

    MFSmallWindowCoordinator *coordinator = context.coordinator;
    MFSmallWindowShellPresenter *presenter = context.presenter;
    id<MFHostedSceneSession> session = coordinator.activeSession;
    [[MFSceneTaskLifecycleBridge sharedBridge] stopProtectingSession:session];
    // Remove the visible shell synchronously. Private presenter cleanup may
    // finish a moment later, but a destroyed Scene must never leave a black
    // interaction surface on screen.
    if (presenter != nil) {
        [presenter detachHostViewForRequest:coordinator.activeRequest];
    }

    BOOL ownedRouterTransition = self.admissionController.transitionInFlight &&
        [self.admissionController.transitionBundleIdentifier isEqualToString:bundleIdentifier];
    BOOL fulfilledPendingEviction =
        [self.admissionController.pendingInteractiveReplacementBundleIdentifier
            isEqualToString:bundleIdentifier];
    NSString *routerTransitionToFinish = ownedRouterTransition ?
        bundleIdentifier : (fulfilledPendingEviction ?
            self.admissionController.transitionBundleIdentifier : nil);
    NSUInteger routerGeneration = self.admissionController.transitionGeneration;
    id retainedTask = [self.routingComponent retainedBackgroundTaskForBundleIdentifier:bundleIdentifier];

    void (^finishInvalidation)(NSError *) = ^(NSError *cleanupError) {
        if (worker.context != context ||
            [self.routingComponent bundleSessionForBundleIdentifier:bundleIdentifier] != worker ||
            [self.routingComponent.sessionRegistry recordForBundleIdentifier:bundleIdentifier] != record ||
            record.sessionContext != context) return;
        [worker clearBootstrapUnderlayWithReason:
            @"exact-scene-destroyed"];
        context.coordinator = nil;
        [self replacePresenter:nil inContext:context];
        context.transitionInFlight = NO;
        record.transitionInFlight = NO;
        if ([self.routingComponent retainedBackgroundTaskForBundleIdentifier:bundleIdentifier] == retainedTask)
            [self.routingComponent removeRetainedBackgroundTaskForBundleIdentifier:bundleIdentifier];
        [self.routingComponent.sessionRegistry removeRecord:record error:nil];
        [self.routingComponent detachWorkerForBundleIdentifier:bundleIdentifier];
        BOOL sameRouterGeneration = self.admissionController.transitionGeneration == routerGeneration;
        if (fulfilledPendingEviction && sameRouterGeneration &&
            [self.admissionController.pendingInteractiveReplacementBundleIdentifier isEqualToString:bundleIdentifier]) {
            self.admissionController.pendingInteractiveReplacementBundleIdentifier = nil;
        }
        if (sameRouterGeneration && [self.admissionController.fullscreenTargetBundleIdentifier isEqualToString:
                bundleIdentifier]) {
            self.admissionController.fullscreenTargetBundleIdentifier = nil;
        }
        [worker recordReportEvent:@"scene-destroyed-session-invalidated"
                          details:@{
            @"sceneHandleToken": MFSmallWindowObjectToken(sceneHandle),
            @"sceneToken": MFSmallWindowObjectToken(scene),
            @"cleanupError": cleanupError.localizedDescription ?: @"",
            @"oldCallbacksInvalidated": @YES,
            @"overlayDetached": @YES,
            @"applicationTaskPreserved": @NO
        }
                         terminal:YES];
        [self persistRootActiveSessionIndex];
        if (routerTransitionToFinish.length > 0 && sameRouterGeneration) {
            [self finishRouterTransitionForBundleIdentifier:
                routerTransitionToFinish expectedGeneration:routerGeneration
                reason:@"exact-scene-destroyed"];
        } else if (!self.admissionController.transitionInFlight) {
            [self.routingComponent.launcherController setHiddenForActiveWindow:NO];
            [self.routingComponent.launcherController setInputSuppressedForTransition:NO];
            [self drainPendingRouterRequest];
        }
    };

    BOOL floatingCoordinator = coordinator != nil && session != nil &&
        coordinator.activeRequest != nil &&
        (coordinator.state == MFSmallWindowStateLightweight ||
         coordinator.state == MFSmallWindowStateMini ||
         coordinator.state == MFSmallWindowStateEdgeHidden);
    if (floatingCoordinator) {
        [coordinator closeAfterWorkspaceCommitWithCompletion:^(
            __unused id<MFHostedSceneSession> preservedSession,
            NSError *cleanupError
        ) {
            finishInvalidation(cleanupError);
        }];
    } else {
        finishInvalidation(nil);
    }
}

- (BOOL)validateFloatingContractForWorker:(MFSmallWindowService *)worker
                      expectedPresentation:
                          (MFSmallWindowSessionPresentation)presentation
                           requireSettled:(BOOL)requireSettled
                               diagnostics:
                          (NSDictionary<NSString *, id> * _Nullable * _Nullable)
                              diagnostics
                                      error:(NSError **)error {
    return [self validateFloatingContractForWorker:worker
                         expectedPresentation:presentation
                              requireSettled:requireSettled
               allowAuthoritativeSurfaceLoss:NO
                                  diagnostics:diagnostics
                                         error:error];
}

- (BOOL)validateFloatingContractForWorker:(MFSmallWindowService *)worker
                      expectedPresentation:
                          (MFSmallWindowSessionPresentation)presentation
                           requireSettled:(BOOL)requireSettled
            allowAuthoritativeSurfaceLoss:
                          (BOOL)allowAuthoritativeSurfaceLoss
                               diagnostics:
                          (NSDictionary<NSString *, id> * _Nullable * _Nullable)
                              diagnostics
                                      error:(NSError **)error {
    MFSmallWindowSessionContext *context = worker.context;
    MFSmallWindowSessionRecord *record = context == nil ? nil :
        [self.routingComponent.sessionRegistry recordForBundleIdentifier:
            context.bundleIdentifier];
    MFSmallWindowCoordinator *coordinator = context.coordinator;
    MFSmallWindowShellPresenter *presenter = context.presenter;
    id<MFHostedSceneSession> session = coordinator.activeSession;

    MFSmallWindowState expectedState = MFSmallWindowStateClosed;
    MFSmallWindowShellPresentationMode expectedMode =
        MFSmallWindowShellPresentationModeDetached;
    MFSmallWindowShellInputContract expectedInput =
        MFSmallWindowShellInputContractNone;
    BOOL knownPresentation = YES;
    switch (presentation) {
        case MFSmallWindowSessionPresentationLightweight:
            expectedState = MFSmallWindowStateLightweight;
            expectedMode = MFSmallWindowShellPresentationModeLightweight;
            expectedInput =
                MFSmallWindowShellInputContractLightweightClientAndShell;
            break;
        case MFSmallWindowSessionPresentationMini:
            expectedState = MFSmallWindowStateMini;
            expectedMode = MFSmallWindowShellPresentationModeMini;
            expectedInput = MFSmallWindowShellInputContractMiniShield;
            break;
        case MFSmallWindowSessionPresentationEdgeHidden:
            expectedState = MFSmallWindowStateEdgeHidden;
            expectedMode = MFSmallWindowShellPresentationModeEdgeHidden;
            expectedInput = MFSmallWindowShellInputContractEdgeCapsule;
            break;
        case MFSmallWindowSessionPresentationNone:
            knownPresentation = NO;
            break;
    }

    id scene = [session respondsToSelector:@selector(sceneObject)] ?
        session.sceneObject : nil;
    id handle = [session respondsToSelector:@selector(sceneHandleObject)] ?
        session.sceneHandleObject : nil;
    NSDictionary<NSString *, id> *sessionSnapshot =
        [session respondsToSelector:@selector(diagnosticSnapshot)] ?
            session.diagnosticSnapshot : @{};
    NSDictionary<NSString *, id> *presentationReadiness =
        [sessionSnapshot[@"presentationReadiness"]
            isKindOfClass:NSDictionary.class] ?
            sessionSnapshot[@"presentationReadiness"] : @{};
    id rawProcessToken = sessionSnapshot[@"clientProcessToken"] ?:
        sessionSnapshot[@"processToken"] ?:
        presentationReadiness[@"clientProcessToken"];
    NSString *processToken = [rawProcessToken isKindOfClass:NSString.class] ?
        rawProcessToken : @"";
    NSString *sceneToken = MFSmallWindowObjectToken(scene);
    NSString *handleToken = MFSmallWindowObjectToken(handle);
    NSString *activeBundleIdentifier = coordinator.activeRequest.bundleIdentifier;

    NSError *registryError = nil;
    BOOL registryValid = record != nil && knownPresentation &&
        record.presentation == presentation &&
        !record.workspaceFullRetained &&
        (requireSettled ?
            [self.routingComponent.sessionRegistry validateStableRecord:record
                    expectedPresentation:presentation
                                   error:&registryError] :
            [self.routingComponent.sessionRegistry validateInvariantsWithError:&registryError]);
    BOOL contextStable = !requireSettled ||
        (!record.isTransitionInFlight && !context.isTransitionInFlight);
    MFSmallWindowIdentityValue *expectedIdentity =
        [[MFSmallWindowIdentityValue alloc]
            initWithBundleIdentifier:context.bundleIdentifier
                           sceneToken:record.sceneToken
                          handleToken:record.handleToken
                         processToken:record.processToken
                           generation:record.operationGeneration
                                owner:MFSmallWindowValidationOwnerFloating
                                phase:MFSmallWindowValidationPhaseRoleContract];
    MFSmallWindowIdentityValue *observedIdentity =
        [[MFSmallWindowIdentityValue alloc]
            initWithBundleIdentifier:session.bundleIdentifier
                           sceneToken:sceneToken
                          handleToken:handleToken
                         processToken:processToken
                           generation:record.operationGeneration
                                owner:MFSmallWindowValidationOwnerFloating
                                phase:MFSmallWindowValidationPhaseRoleContract];
    MFSmallWindowValidationResult *identityResult =
        MFSmallWindowValidateIdentity(expectedIdentity, observedIdentity);
    BOOL identityStable = identityResult.valid;
    BOOL leaseStable = context != nil &&
        MFSmallWindowSurfaceLeaseIsValid([context surfaceLeasePointer]) &&
        context.surfaceLease.owner ==
            MFSmallWindowSurfaceOwnerMeiFlowFloating &&
        context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseIdle &&
        [context.surfaceLeaseBundleIdentifier isEqualToString:
            context.bundleIdentifier];
    NSDictionary<NSString *, id> *inputContractDetails = presenter == nil ? @{} :
        [presenter inputContractDiagnosticSnapshot];
    BOOL inputContractSatisfied = [inputContractDetails[@"satisfied"] boolValue];
    NSDictionary<NSString *, id> *displayWorkspaceContract =
        presenter == nil ? @{} :
            [presenter displayWorkspaceContractDiagnosticSnapshot];
    BOOL displayWorkspaceContractRequired = requireSettled &&
        context.activeOpenUsesBootstrapHandoff;
    BOOL displayWorkspaceStable = !displayWorkspaceContractRequired ||
        [displayWorkspaceContract[@"satisfied"] boolValue];
    BOOL presenterStructureStable = presenter != nil &&
        presenter.hostRevealed &&
        context.activeHostRevealed &&
        presenter.presentationMode == expectedMode &&
        presenter.inputContract == expectedInput;
    // The transactional synchronization call deliberately uses
    // requireSettled=NO before z-order and input ownership are reconciled. Keep
    // identity, lease, object graph, role, and host-reveal gates mandatory, but
    // reserve the executable input contract for the final settled validation.
    BOOL presenterStable = presenterStructureStable &&
        (!requireSettled || inputContractSatisfied) &&
        displayWorkspaceStable;
    NSDictionary<NSString *, id> *surfaceBinding =
        presenter != nil && session != nil ?
            [presenter surfaceBindingSnapshotForSession:session] : @{};
    BOOL exactStructuralBinding =
        [surfaceBinding[@"sessionPhaseReady"] boolValue] &&
        [surfaceBinding[@"expectedHostMatchesPresentationView"] boolValue] &&
        [surfaceBinding[@"shellHostMatchesExpectedHost"] boolValue] &&
        [surfaceBinding[@"hostAttachedToShell"] boolValue] &&
        [surfaceBinding[@"hostWindowMatchesOverlay"] boolValue] &&
        [surfaceBinding[@"hostWindowSceneMatchesOverlay"] boolValue];
    BOOL liveSurfaceBindingValid =
        [surfaceBinding[@"liveSurfaceBindingValid"] boolValue];
    BOOL structuralBindingValid =
        [surfaceBinding[@"structuralBindingValid"] boolValue];
    BOOL authoritativeSurfaceLossAccepted = requireSettled &&
        allowAuthoritativeSurfaceLoss && structuralBindingValid &&
        !liveSurfaceBindingValid;
    BOOL surfaceBindingStable = !requireSettled ||
        (presentation == MFSmallWindowSessionPresentationEdgeHidden ?
            exactStructuralBinding :
            (liveSurfaceBindingValid ||
             authoritativeSurfaceLossAccepted));
    BOOL objectStable = self.isRootService && worker != nil && context != nil &&
        record != nil && record.sessionContext == context &&
        [self.routingComponent bundleSessionForBundleIdentifier:context.bundleIdentifier] == worker &&
        record.coordinator == coordinator && record.presenter == presenter &&
        coordinator != nil && session != nil &&
        coordinator.state == expectedState &&
        [activeBundleIdentifier isEqualToString:context.bundleIdentifier];
    BOOL stable = registryValid && contextStable && identityStable &&
        leaseStable && presenterStable && surfaceBindingStable &&
        objectStable;

    NSDictionary<NSString *, id> *snapshot = @{
        @"bundleIdentifier": context.bundleIdentifier ?: @"",
        @"expectedPresentation": MFSmallWindowPresentationName(presentation),
        @"actualPresentation": record == nil ? @"missing" :
            MFSmallWindowPresentationName(record.presentation),
        @"expectedCoordinatorState": MFSmallWindowStateName(expectedState),
        @"actualCoordinatorState": coordinator == nil ? @"missing" :
            MFSmallWindowStateName(coordinator.state),
        @"expectedPresenterMode":
            MFSmallWindowShellPresentationModeName(expectedMode),
        @"actualPresenterMode": presenter == nil ? @"missing" :
            MFSmallWindowShellPresentationModeName(presenter.presentationMode),
        @"expectedInputContract": MFSmallWindowShellInputContractName(expectedInput),
        @"actualInputContract": presenter == nil ? @"missing" :
            MFSmallWindowShellInputContractName(presenter.inputContract),
        @"requireSettled": @(requireSettled),
        @"registryValid": @(registryValid),
        @"contextStable": @(contextStable),
        @"identityStable": @(identityStable),
        @"identityValidationFailure": @(identityResult.failureReason),
        @"leaseStable": @(leaseStable),
        @"presenterStructureStable": @(presenterStructureStable),
        @"presenterStable": @(presenterStable),
        @"inputContractSatisfied": @(inputContractSatisfied),
        @"inputContractDetails": inputContractDetails,
        @"displayWorkspaceContractRequired": @(
            displayWorkspaceContractRequired),
        @"displayWorkspaceStable": @(displayWorkspaceStable),
        @"displayWorkspaceContract": displayWorkspaceContract ?: @{},
        @"surfaceBindingStable": @(surfaceBindingStable),
        @"liveSurfaceBindingValid": @(liveSurfaceBindingValid),
        @"structuralBindingValid": @(structuralBindingValid),
        @"exactStructuralBinding": @(exactStructuralBinding),
        @"allowAuthoritativeSurfaceLoss":
            @(allowAuthoritativeSurfaceLoss),
        @"authoritativeSurfaceLossAccepted":
            @(authoritativeSurfaceLossAccepted),
        @"surfaceBinding":
            MFCompactSurfaceBindingDiagnostics(surfaceBinding),
        @"objectStable": @(objectStable),
        @"hostRevealed": @(presenter.hostRevealed),
        @"contextHostRevealed": @(context.activeHostRevealed),
        @"recordTransitionInFlight": @(record.isTransitionInFlight),
        @"contextTransitionInFlight": @(context.isTransitionInFlight),
        @"sceneToken": sceneToken,
        @"handleToken": handleToken,
        @"processToken": processToken,
        @"surfaceOwner": @(context.surfaceLease.owner),
        @"surfaceTransferPhase": @(context.surfaceLease.transferPhase),
        @"registryError": registryError.localizedDescription ?: @""
    };
    if (diagnostics != NULL) {
        *diagnostics = snapshot;
    }
    if (!stable && error != NULL) {
        *error = [NSError errorWithDomain:
            MFSmallWindowSessionRegistryErrorDomain
                                     code:120
                                 userInfo:@{
            NSLocalizedDescriptionKey:
                @"Coordinator, Presenter, Registry, input owner, identity, and SurfaceLease do not form one stable floating state.",
            @"diagnostics": snapshot
        }];
    }
    return stable;
}

- (void)retireWorkspaceFullRecordToBackgroundTask:
            (MFSmallWindowSessionRecord *)record
                                             reason:(NSString *)reason {
    if (!self.isRootService || record == nil || record.isTransitionInFlight ||
        record.presentation != MFSmallWindowSessionPresentationNone ||
        !record.workspaceFullRetained) {
        return;
    }
    NSString *bundleIdentifier = record.bundleIdentifier ?: @"";
    MFSmallWindowService *worker = [self.routingComponent bundleSessionForBundleIdentifier:bundleIdentifier];
    if (worker == nil || record.sessionContext != worker.context) {
        return;
    }
    MFSmallWindowSessionContext *context = worker.context;
    id<MFHostedSceneSession> retainedSession =
        context.workspaceFullRetainedSession ?:
        [worker.routingComponent retainedBackgroundTaskForBundleIdentifier:bundleIdentifier] ?:
        [self.routingComponent retainedBackgroundTaskForBundleIdentifier:bundleIdentifier];
    NSString *sessionSceneToken = MFSmallWindowObjectToken(
        [retainedSession respondsToSelector:@selector(sceneObject)] ?
            retainedSession.sceneObject : nil);
    NSString *sessionHandleToken = MFSmallWindowObjectToken(
        [retainedSession respondsToSelector:@selector(sceneHandleObject)] ?
            retainedSession.sceneHandleObject : nil);
    NSString *sessionProcessToken =
        MFSmallWindowSessionProcessToken(retainedSession);
    BOOL exactRetainedTask = retainedSession != nil &&
        [retainedSession.bundleIdentifier isEqualToString:bundleIdentifier] &&
        record.sceneToken.length > 0 && record.handleToken.length > 0 &&
        record.processToken.length > 0 &&
        [record.sceneToken isEqualToString:sessionSceneToken] &&
        [record.handleToken isEqualToString:sessionHandleToken] &&
        [record.processToken isEqualToString:sessionProcessToken];

    NSError *removeError = nil;
    if (![self.routingComponent.sessionRegistry removeRecord:record error:&removeError]) {
        NSLog(@"[MeiFlow] small-window router stage=workspace-full-retire-rejected bundle=%@ reason=%@ error=%@",
              bundleIdentifier, reason ?: @"unknown", removeError);
        return;
    }
    if (exactRetainedTask) {
        [self.routingComponent setRetainedBackgroundTask:retainedSession forBundleIdentifier:bundleIdentifier];
    } else {
        [self.routingComponent removeRetainedBackgroundTaskForBundleIdentifier:bundleIdentifier];
    }
    context.workspaceFullRetainedSession = nil;
    context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
        MFSmallWindowSurfaceOwnerNone,
        MFSmallWindowUnderlayPolicyHome
    );
    context.transitionInFlight = NO;
    if ([self.routingComponent bundleSessionForBundleIdentifier:bundleIdentifier] == worker) {
        [self.routingComponent detachWorkerForBundleIdentifier:bundleIdentifier];
    }
    if ([self.admissionController.fullscreenTargetBundleIdentifier isEqualToString:
            bundleIdentifier]) {
        self.admissionController.fullscreenTargetBundleIdentifier = nil;
    }
    NSLog(@"[MeiFlow] small-window router stage=workspace-full-retired-to-background-task bundle=%@ reason=%@ exactTaskRetained=%@",
          bundleIdentifier, reason ?: @"unknown",
          exactRetainedTask ? @"yes" : @"no");
}

- (void)reconcileWorkspaceFullRecordsForFrontmostBundleIdentifier:
            (NSString *)frontmostBundleIdentifier
                                                   resolutionState:
            (MFFrontmostApplicationResolutionState)resolutionState
                                                            reason:
            (NSString *)reason {
    if (!self.isRootService ||
        resolutionState == MFFrontmostApplicationResolutionStateUnresolved) {
        return;
    }
    for (MFSmallWindowSessionRecord *record in
            [self.routingComponent.sessionRegistry.records copy]) {
        if (record.presentation != MFSmallWindowSessionPresentationNone ||
            !record.workspaceFullRetained || record.isTransitionInFlight) {
            continue;
        }
        BOOL remainsBase =
            resolutionState ==
                MFFrontmostApplicationResolutionStateApplication &&
            frontmostBundleIdentifier.length > 0 &&
            [record.bundleIdentifier isEqualToString:
                frontmostBundleIdentifier];
        if (!remainsBase) {
            [self retireWorkspaceFullRecordToBackgroundTask:record
                                                     reason:reason];
        }
    }
    [self persistRootActiveSessionIndex];
}

- (void)retireWorkspaceFullRecordsExceptBundleIdentifier:
            (NSString *)bundleIdentifier
                                                     reason:
            (NSString *)reason {
    if (!self.isRootService) {
        return;
    }
    for (MFSmallWindowSessionRecord *record in
            [self.routingComponent.sessionRegistry.records copy]) {
        if (record.presentation == MFSmallWindowSessionPresentationNone &&
            record.workspaceFullRetained && !record.isTransitionInFlight &&
            ![record.bundleIdentifier isEqualToString:bundleIdentifier]) {
            [self retireWorkspaceFullRecordToBackgroundTask:record
                                                     reason:reason];
        }
    }
}

- (BOOL)validateWorkspaceFullContractForWorker:
            (MFSmallWindowService *)worker
                                     diagnostics:
            (NSDictionary<NSString *, id> * _Nullable * _Nullable)diagnostics
                                           error:(NSError **)error {
    MFSmallWindowSessionContext *context = worker.context;
    NSString *bundleIdentifier = context.bundleIdentifier ?: @"";
    MFSmallWindowSessionRecord *record = context == nil ? nil :
        [self.routingComponent.sessionRegistry recordForBundleIdentifier:
            bundleIdentifier];
    NSError *registryError = nil;
    BOOL registryValid = record != nil &&
        [self.routingComponent.sessionRegistry validateStableRecord:record
              expectedPresentation:MFSmallWindowSessionPresentationNone
                             error:&registryError];
    BOOL leaseStable = context != nil &&
        MFSmallWindowSurfaceLeaseIsValid([context surfaceLeasePointer]) &&
        context.surfaceLease.owner == MFSmallWindowSurfaceOwnerWorkspaceFull &&
        context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseIdle &&
        [context.surfaceLeaseBundleIdentifier isEqualToString:
            bundleIdentifier];
    id<MFHostedSceneSession> retainedSession =
        context.workspaceFullRetainedSession;
    id<MFHostedSceneSession> indexedSession = bundleIdentifier.length > 0 ?
        ([worker.routingComponent retainedBackgroundTaskForBundleIdentifier:bundleIdentifier] ?:
            [self.routingComponent retainedBackgroundTaskForBundleIdentifier:bundleIdentifier]) : nil;
    id retainedScene = [retainedSession respondsToSelector:
        @selector(sceneObject)] ? retainedSession.sceneObject : nil;
    id retainedHandle = [retainedSession respondsToSelector:
        @selector(sceneHandleObject)] ? retainedSession.sceneHandleObject : nil;
    NSString *retainedSceneToken = MFSmallWindowObjectToken(retainedScene);
    NSString *retainedHandleToken = MFSmallWindowObjectToken(retainedHandle);
    NSString *retainedProcessToken =
        MFSmallWindowSessionProcessToken(retainedSession);
    BOOL exactRetainedSession = retainedSession != nil &&
        retainedSession == indexedSession &&
        retainedSession.phase == MFHostedSceneSessionPhaseBackgrounded &&
        [retainedSession.bundleIdentifier isEqualToString:bundleIdentifier];
    BOOL objectStable = self.isRootService && worker != nil && context != nil &&
        record != nil && record.sessionContext == context &&
        [self.routingComponent bundleSessionForBundleIdentifier:bundleIdentifier] == worker &&
        context.coordinator == nil && context.presenter == nil &&
        record.coordinator == nil && record.presenter == nil &&
        exactRetainedSession && !context.isTransitionInFlight &&
        !record.isTransitionInFlight;
    BOOL identityStable = record.sceneToken.length > 0 &&
        record.handleToken.length > 0 && record.processToken.length > 0 &&
        retainedScene != nil && retainedHandle != nil &&
        retainedProcessToken.length > 0 &&
        [record.sceneToken isEqualToString:retainedSceneToken] &&
        [record.handleToken isEqualToString:retainedHandleToken] &&
        [record.processToken isEqualToString:retainedProcessToken];
    NSString *frontmostBundleIdentifier = @"";
    MFFrontmostApplicationResolutionState frontmostState =
        MFResolveFrontmostApplication(&frontmostBundleIdentifier, NULL);
    BOOL baseOwnerStable =
        frontmostState == MFFrontmostApplicationResolutionStateApplication &&
        [frontmostBundleIdentifier isEqualToString:bundleIdentifier];
    BOOL stable = registryValid && leaseStable && objectStable &&
        identityStable && baseOwnerStable;
    NSDictionary<NSString *, id> *snapshot = @{
        @"bundleIdentifier": context.bundleIdentifier ?: @"",
        @"registryValid": @(registryValid),
        @"leaseStable": @(leaseStable),
        @"objectStable": @(objectStable),
        @"identityStable": @(identityStable),
        @"baseOwnerStable": @(baseOwnerStable),
        @"frontmostResolutionState": @(frontmostState),
        @"frontmostBundleIdentifier": frontmostBundleIdentifier ?: @"",
        @"presentation": record == nil ? @"missing" :
            MFSmallWindowPresentationName(record.presentation),
        @"workspaceFullRetained": @(record.workspaceFullRetained),
        @"hasCoordinator": @(context.coordinator != nil),
        @"hasPresenter": @(context.presenter != nil),
        @"hasRetainedSession": @(retainedSession != nil),
        @"exactRetainedSession": @(exactRetainedSession),
        @"retainedSessionMatchesIndex": @(retainedSession == indexedSession),
        @"retainedSessionPhase": @(retainedSession.phase),
        @"surfaceOwner": @(context.surfaceLease.owner),
        @"surfaceTransferPhase": @(context.surfaceLease.transferPhase),
        @"sceneToken": record.sceneToken ?: @"",
        @"handleToken": record.handleToken ?: @"",
        @"processToken": record.processToken ?: @"",
        @"retainedSceneToken": retainedSceneToken,
        @"retainedHandleToken": retainedHandleToken,
        @"retainedProcessToken": retainedProcessToken,
        @"registryError": registryError.localizedDescription ?: @""
    };
    if (diagnostics != NULL) {
        *diagnostics = snapshot;
    }
    if (!stable && error != NULL) {
        *error = [NSError errorWithDomain:
            MFSmallWindowSessionRegistryErrorDomain
                                     code:121
                                 userInfo:@{
            NSLocalizedDescriptionKey:
                @"Registry retention, object lifetime, identity, and SurfaceLease do not form one stable WorkspaceFull state.",
            @"diagnostics": snapshot
        }];
    }
    return stable;
}

- (BOOL)synchronizeRecordForWorker:(MFSmallWindowService *)worker
                        presentation:(MFSmallWindowSessionPresentation)presentation {
    if (!self.isRootService || worker == nil || worker.context == nil) {
        return NO;
    }
    MFSmallWindowSessionRecord *record =
        [self.routingComponent.sessionRegistry recordForBundleIdentifier:
            worker.context.bundleIdentifier];
    if (record == nil || record.sessionContext != worker.context) {
        return NO;
    }
    MFSmallWindowCoordinator *coordinator =
        (MFSmallWindowCoordinator *)worker.context.coordinator;
    id<MFHostedSceneSession> session = coordinator.activeSession;
    id oldCoordinator = record.coordinator;
    id oldPresenter = record.presenter;
    record.coordinator = coordinator;
    record.presenter = worker.context.presenter;
    NSString *oldSceneToken = record.sceneToken;
    NSString *oldHandleToken = record.handleToken;
    NSString *oldProcessToken = record.processToken;
    MFSmallWindowSessionPresentation oldPresentation = record.presentation;
    BOOL oldWorkspaceFullRetained = record.workspaceFullRetained;
    record.sceneToken = MFSmallWindowObjectToken(
        [session respondsToSelector:@selector(sceneObject)] ?
            session.sceneObject : nil);
    record.handleToken = MFSmallWindowObjectToken(
        [session respondsToSelector:@selector(sceneHandleObject)] ?
            session.sceneHandleObject : nil);
    NSDictionary<NSString *, id> *snapshot =
        [session respondsToSelector:@selector(diagnosticSnapshot)] ?
            session.diagnosticSnapshot : @{};
    NSDictionary<NSString *, id> *presentationReadiness =
        [snapshot[@"presentationReadiness"] isKindOfClass:NSDictionary.class] ?
            snapshot[@"presentationReadiness"] : @{};
    id processToken = snapshot[@"clientProcessToken"] ?:
        snapshot[@"processToken"] ?:
        presentationReadiness[@"clientProcessToken"];
    record.processToken = [processToken isKindOfClass:NSString.class] ?
        processToken : @"";
    NSError *registryError = nil;
    NSDictionary<NSString *, id> *contractDiagnostics = nil;
    if (![self.routingComponent.sessionRegistry updateRecord:record
                                presentation:presentation
                                       error:&registryError] ||
        ![self.routingComponent.sessionRegistry validateInvariantsWithError:&registryError] ||
        ![self validateFloatingContractForWorker:worker
                             expectedPresentation:presentation
                                  requireSettled:NO
                                      diagnostics:&contractDiagnostics
                                             error:&registryError]) {
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=record-sync-contract-v121 bundle=%@ presentation=%@ registryValid=%d contextStable=%d identityStable=%d leaseStable=%d presenterStructureStable=%d presenterStable=%d inputContractSatisfied=%d surfaceBindingStable=%d liveSurfaceBinding=%d structuralBinding=%d objectStable=%d expectedCoordinator=%@ actualCoordinator=%@ expectedMode=%@ actualMode=%@ expectedInput=%@ actualInput=%@ hostRevealed=%d contextHostRevealed=%d recordTransition=%d contextTransition=%d surfaceOwner=%ld surfacePhase=%ld scene=%@ handle=%@ process=%@ registryError=%@ businessMutation=0",
              record.bundleIdentifier ?: @"",
              MFSmallWindowPresentationName(presentation),
              [contractDiagnostics[@"registryValid"] boolValue],
              [contractDiagnostics[@"contextStable"] boolValue],
              [contractDiagnostics[@"identityStable"] boolValue],
              [contractDiagnostics[@"leaseStable"] boolValue],
              [contractDiagnostics[@"presenterStructureStable"] boolValue],
              [contractDiagnostics[@"presenterStable"] boolValue],
              [contractDiagnostics[@"inputContractSatisfied"] boolValue],
              [contractDiagnostics[@"surfaceBindingStable"] boolValue],
              [contractDiagnostics[@"liveSurfaceBindingValid"] boolValue],
              [contractDiagnostics[@"structuralBindingValid"] boolValue],
              [contractDiagnostics[@"objectStable"] boolValue],
              contractDiagnostics[@"expectedCoordinatorState"] ?: @"",
              contractDiagnostics[@"actualCoordinatorState"] ?: @"",
              contractDiagnostics[@"expectedPresenterMode"] ?: @"",
              contractDiagnostics[@"actualPresenterMode"] ?: @"",
              contractDiagnostics[@"expectedInputContract"] ?: @"",
              contractDiagnostics[@"actualInputContract"] ?: @"",
              [contractDiagnostics[@"hostRevealed"] boolValue],
              [contractDiagnostics[@"contextHostRevealed"] boolValue],
              [contractDiagnostics[@"recordTransitionInFlight"] boolValue],
              [contractDiagnostics[@"contextTransitionInFlight"] boolValue],
              (long)[contractDiagnostics[@"surfaceOwner"] integerValue],
              (long)[contractDiagnostics[@"surfaceTransferPhase"] integerValue],
              contractDiagnostics[@"sceneToken"] ?: @"",
              contractDiagnostics[@"handleToken"] ?: @"",
              contractDiagnostics[@"processToken"] ?: @"",
              registryError.localizedDescription ?: @"");
        record.sceneToken = oldSceneToken;
        record.handleToken = oldHandleToken;
        record.processToken = oldProcessToken;
        record.presentation = oldPresentation;
        record.workspaceFullRetained = oldWorkspaceFullRetained;
        record.coordinator = oldCoordinator;
        record.presenter = oldPresenter;
        NSLog(@"[MeiFlow] small-window router stage=record-sync-failed bundle=%@ error=%@ contract=%@",
              record.bundleIdentifier, registryError,
              contractDiagnostics ?: @{});
        return NO;
    }
    return YES;
}

- (BOOL)prepareTargetForFullscreenWorker:(MFSmallWindowService *)worker
                                      error:(NSError **)error {
    if (!self.isRootService || worker == nil ||
        self.admissionController.transitionInFlight) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:MFSmallWindowSessionRegistryErrorDomain
                                         code:105
                                     userInfo:@{
                NSLocalizedDescriptionKey:
                    @"A global session transition is already in flight."
            }];
        }
        return NO;
    }
    MFSmallWindowSessionRecord *target =
        [self.routingComponent.sessionRegistry recordForBundleIdentifier:
            worker.context.bundleIdentifier];
    MFSmallWindowCoordinator *coordinator = worker.context.coordinator;
    if (target == nil || target.sessionContext != worker.context ||
        coordinator.state != MFSmallWindowStateLightweight ||
        target.presentation != MFSmallWindowSessionPresentationLightweight ||
        target.isTransitionInFlight) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:MFSmallWindowSessionRegistryErrorDomain
                                         code:106
                                     userInfo:@{NSLocalizedDescriptionKey:
                @"Fullscreen handoff requires the exact stable Lightweight record."}];
        }
        return NO;
    }
    NSDictionary<NSString *, id> *contract = nil;
    NSError *contractError = nil;
    if (![self validateFloatingContractForWorker:worker
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:&contract
                            error:&contractError]) {
        [worker recordReportEvent:@"fullscreen-source-contract-rejected"
                          details:@{
            @"error": contractError.localizedDescription ?: @"",
            @"contract": contract ?: @{}
        }
                         terminal:NO];
        if (error != NULL) {
            *error = contractError;
        }
        [self requestCloseWorker:worker
                          reason:@"fullscreen-source-contract-invalid"];
        return NO;
    }
    self.admissionController.transitionInFlight = YES;
    self.admissionController.transitionBundleIdentifier = target.bundleIdentifier;
    self.admissionController.transitionGeneration += 1;
    self.admissionController.transitionRequiresGeneration = NO;
    self.admissionController.fullscreenTargetBundleIdentifier = target.bundleIdentifier;
    target.transitionInFlight = YES;
    worker.context.transitionInFlight = YES;
    [self reconcileKeyboardExternalizationStateForReason:
        @"fullscreen-transition-started"];
    [self.routingComponent.launcherController setInputSuppressedForTransition:YES];
    return YES;
}

- (void)cancelPreparedFullscreenForWorker:(MFSmallWindowService *)worker
                                    reason:(NSString *)reason {
    if (!self.isRootService || worker == nil) {
        return;
    }
    MFSmallWindowSessionRecord *target =
        [self.routingComponent.sessionRegistry recordForBundleIdentifier:
            worker.context.bundleIdentifier];
    NSError *resumeError = nil;
    BOOL resumedIfNeeded = YES;
    if (worker.context.presenter.presentationMode ==
            MFSmallWindowShellPresentationModeFrozenHandoff) {
        resumedIfNeeded = [worker.context.presenter
            resumeClientSurfaceWithReason:
                @"fullscreen-preparation-cancelled"
                                  error:&resumeError];
    }
    target.transitionInFlight = NO;
    worker.context.transitionInFlight = NO;
    if ([self.admissionController.fullscreenTargetBundleIdentifier isEqualToString:
            worker.context.bundleIdentifier]) {
        self.admissionController.fullscreenTargetBundleIdentifier = nil;
    }
    NSDictionary<NSString *, id> *contract = nil;
    NSError *contractError = nil;
    BOOL stableLightweight = resumedIfNeeded &&
        [self validateFloatingContractForWorker:worker
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:&contract
                            error:&contractError];
    [worker recordReportEvent:@"fullscreen-preparation-rolled-back"
                      details:@{
        @"reason": reason ?: @"unknown",
        @"mountedPresentationPreserved": @(stableLightweight),
        @"resumedIfNeeded": @(resumedIfNeeded),
        @"resumeError": resumeError.localizedDescription ?: @"",
        @"stableLightweight": @(stableLightweight),
        @"contractError": contractError.localizedDescription ?: @"",
        @"contract": contract ?: @{},
        @"failClosed": @(!stableLightweight)
    }
                     terminal:NO];
    if (!stableLightweight) {
        [self requestCloseWorker:worker
                          reason:@"fullscreen-cancel-contract-failed"];
    }
    [self finishRouterTransitionForBundleIdentifier:
        worker.context.bundleIdentifier reason:reason];
}

// A Mini tap while this window's floating owner is still being committed:
// SpringBoard is finishing Home behind the live card (0.5-1.3 s), and the
// router queues the restore until then. The role switches now instead, so the
// commit records Lightweight and the queued open finds nothing left to do.
- (BOOL)restoreLightweightBeforeFloatingCommitForCoordinator:(MFSmallWindowCoordinator *)coordinator {
    MFSmallWindowSessionContext *context = self.context;
    MFSmallWindowSessionRegistry *registry = self.router.routingComponent.sessionRegistry;
    if (!NSThread.isMainThread || context == nil || coordinator == nil ||
        context.coordinator != coordinator || !context.isTransitionInFlight ||
        context.pendingInitialPresentation != MFSmallWindowInitialPresentationMini ||
        coordinator.state != MFSmallWindowStateMini ||
        context.presenter.presentationMode != MFSmallWindowShellPresentationModeMini) {
        return NO;
    }
    MFSmallWindowSessionRecord *record =
        [registry recordForBundleIdentifier:context.bundleIdentifier];
    MFSmallWindowSessionRecord *interactive = registry.interactiveRecord;
    NSString *refusal = nil;
    if (record == nil || record.sessionContext != context) refusal = @"record-mismatch";
    // Another Lightweight window would have to be demoted first; that is the
    // router's exchange once the commit is through, not an early switch.
    else if (interactive != nil && interactive != record) refusal = @"other-lightweight-window";
    NSError *error = nil;
    BOOL restored = refusal == nil && [coordinator restoreLightweightWithError:&error];
    if (restored) {
        context.pendingInitialPresentation = MFSmallWindowInitialPresentationLightweight;
        context.pendingMiniAnchorSideValid = NO;
    }
    NSLog(@"[MeiFlow] small-window router stage=mini-tap-before-commit-v378 bundle=%@ restored=%d refusal=%@ error=%@",
          context.bundleIdentifier ?: @"", restored, refusal ?: @"", error.localizedDescription ?: @"");
    return restored;
}

- (BOOL)workerDidCommitFloatingPresentation:(MFSmallWindowService *)worker {
    if (!self.isRootService || worker == nil) {
        return NO;
    }
    MFSmallWindowSessionRecord *record =
        [self.routingComponent.sessionRegistry recordForBundleIdentifier:
            worker.context.bundleIdentifier];
    if (record == nil || record.sessionContext != worker.context ||
        [self.routingComponent bundleSessionForBundleIdentifier:record.bundleIdentifier] != worker) {
        [worker closeActiveWindowWithReason:@"registry-context-mismatch"];
        return NO;
    }
    MFSmallWindowSessionPresentation committedPresentation =
        worker.context.pendingInitialPresentation ==
            MFSmallWindowInitialPresentationMini ?
                MFSmallWindowSessionPresentationMini :
                MFSmallWindowSessionPresentationLightweight;
    MFOpenTimelineMark(@"commit-begin");
    if (![self synchronizeRecordForWorker:worker
                              presentation:committedPresentation]) {
        [worker recordReportEvent:@"session-registry-floating-commit-rejected"
                          details:@{
            @"bundleIdentifier": record.bundleIdentifier,
            @"reason": @"capacity-or-identity-invariant"
        }
                         terminal:NO];
        [worker closeActiveWindowWithReason:
            @"registry-floating-commit-rejected"];
        return NO;
    }
    [self.routingComponent removeRetainedBackgroundTaskForBundleIdentifier:record.bundleIdentifier];
    NSError *zOrderError = nil;
    if (committedPresentation == MFSmallWindowSessionPresentationLightweight &&
        ![worker.context.presenter bringPresentationToFrontWithError:
            &zOrderError]) {
        [worker recordReportEvent:@"new-session-z-order-focus-failed"
                          details:@{
            @"error": zOrderError.localizedDescription ?: @""
        }
                         terminal:NO];
        [worker closeActiveWindowWithReason:@"registry-focus-commit-failed"];
        return NO;
    }
    record.workspaceFullRetained = NO;
    if ([self.admissionController.fullscreenTargetBundleIdentifier isEqualToString:
            record.bundleIdentifier]) {
        self.admissionController.fullscreenTargetBundleIdentifier = nil;
    }
    record.transitionInFlight = NO;
    worker.context.transitionInFlight = NO;
    // Clearing the transition synchronously replays any display reflow that
    // was deferred while the Bootstrap target owned the system Workspace.
    // Compute UIKit hit/input ownership only after that final physical frame.
    [worker.context.presenter reconcileInteractionOwnership];
    NSError *focusError = nil;
    if (committedPresentation == MFSmallWindowSessionPresentationLightweight &&
        ![self.routingComponent.sessionRegistry markRecordFocused:record
                                           atDate:[NSDate date]
                                            error:&focusError]) {
        NSLog(@"[MeiFlow] small-window router stage=focus-commit-failed bundle=%@ error=%@",
              record.bundleIdentifier, focusError);
        [worker closeActiveWindowWithReason:@"registry-focus-commit-failed"];
        return NO;
    }
    NSDictionary<NSString *, id> *inputContract =
        [worker.context.presenter inputContractDiagnosticSnapshot] ?: @{};
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=input-contract-state-v129 bundle=%@ presentation=%@ contract=%@ satisfied=%d hostRevealed=%d hostInput=%d shellInput=%d clientSettling=%d miniTargetEmpty=%d miniOwner=%d edgeReady=%d edgeCenterHit=%d doubleTapArmed=%d doubleTapOutsideContent=%d whiteBarPhysicalEdge=%@ whiteBarGeometrySpace=%@ localDoubleTapFrame=%@ outsidePassThrough=%d outsideCandidates=%lu ownedInteractionCandidates=%lu outsideFailurePoint=%@ outsideFailureHit=%@ neverKey=%d switcherOccluded=%d switcherApplied=%d normalWindowDelivery=%d windowVisualContract=%d overlayHidden=%d overlayAlpha=%.3f overlayInput=%d doubleTapFrame=%@ contentFrame=%@ businessMutation=owned-interaction-sample-exclusion",
          record.bundleIdentifier ?: @"",
          MFSmallWindowPresentationName(committedPresentation),
          inputContract[@"contract"] ?: @"",
          [inputContract[@"satisfied"] boolValue],
          [inputContract[@"hostRevealed"] boolValue],
          [inputContract[@"hostInteractionEnabled"] boolValue],
          [inputContract[@"shellInteractionEnabled"] boolValue],
          [inputContract[@"clientInputSettling"] boolValue],
          [inputContract[@"miniTargetEmpty"] boolValue],
          [inputContract[@"miniSystemOwnerArmed"] boolValue],
          [inputContract[@"edgeCapsuleReady"] boolValue],
          [inputContract[@"edgeCapsuleOwnsCenterHit"] boolValue],
          [inputContract[@"bottomDoubleTapArmed"] boolValue],
          [inputContract[@"bottomDoubleTapOutsideContent"] boolValue],
          inputContract[@"bottomDoubleTapPhysicalEdge"] ?: @"",
          inputContract[@"bottomDoubleTapGeometrySpace"] ?: @"",
          inputContract[@"bottomDoubleTapLocalHitFrame"] ?: @"",
          [inputContract[@"outsideTouchPassesThrough"] boolValue],
          (unsigned long)[inputContract[@"outsideCandidateCount"]
              unsignedIntegerValue],
          (unsigned long)[inputContract[@"ownedInteractionCandidateCount"]
              unsignedIntegerValue],
          inputContract[@"outsideFailurePoint"] ?: @"",
          inputContract[@"outsideFailureHitClass"] ?: @"",
          [inputContract[@"windowsNeverMadeKey"] boolValue],
          [inputContract[@"switcherOccluded"] boolValue],
          [inputContract[@"switcherOcclusionApplied"] boolValue],
          [inputContract[@"normalWindowDeliveryReady"] boolValue],
          [inputContract[@"windowVisualContractSatisfied"] boolValue],
          [inputContract[@"overlayHidden"] boolValue],
          [inputContract[@"overlayAlpha"] doubleValue],
          [inputContract[@"overlayInteractionEnabled"] boolValue],
          inputContract[@"bottomDoubleTapHitFrame"] ?: @"",
          inputContract[@"contentVisualFrame"] ?: @"");
    NSDictionary<NSString *, id> *stableContract = nil;
    NSError *stableContractError = nil;
    if (![self validateFloatingContractForWorker:worker
            expectedPresentation:committedPresentation
                 requireSettled:YES
                     diagnostics:&stableContract
                            error:&stableContractError]) {
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=floating-stable-contract-v121 contractRevision=183 bundle=%@ presentation=%@ registryValid=%d contextStable=%d identityStable=%d leaseStable=%d presenterStructureStable=%d presenterStable=%d inputContractSatisfied=%d displayWorkspaceStable=%d surfaceBindingStable=%d liveSurfaceBinding=%d structuralBinding=%d objectStable=%d recordTransition=%d contextTransition=%d surfaceOwner=%ld surfacePhase=%ld displayWorkspace=%@ error=%@ businessMutation=display-reflow-plus-input-reconciliation",
              record.bundleIdentifier ?: @"",
              MFSmallWindowPresentationName(committedPresentation),
              [stableContract[@"registryValid"] boolValue],
              [stableContract[@"contextStable"] boolValue],
              [stableContract[@"identityStable"] boolValue],
              [stableContract[@"leaseStable"] boolValue],
              [stableContract[@"presenterStructureStable"] boolValue],
              [stableContract[@"presenterStable"] boolValue],
              [stableContract[@"inputContractSatisfied"] boolValue],
              [stableContract[@"displayWorkspaceStable"] boolValue],
              [stableContract[@"surfaceBindingStable"] boolValue],
              [stableContract[@"liveSurfaceBindingValid"] boolValue],
              [stableContract[@"structuralBindingValid"] boolValue],
              [stableContract[@"objectStable"] boolValue],
              [stableContract[@"recordTransitionInFlight"] boolValue],
              [stableContract[@"contextTransitionInFlight"] boolValue],
              (long)[stableContract[@"surfaceOwner"] integerValue],
              (long)[stableContract[@"surfaceTransferPhase"] integerValue],
              stableContract[@"displayWorkspaceContract"] ?: @{},
              stableContractError.localizedDescription ?: @"");
        [worker recordReportEvent:@"floating-stable-contract-rejected"
                          details:@{
            @"error": stableContractError.localizedDescription ?: @"",
            @"contract": stableContract ?: @{},
            @"failClosed": @YES
        }
                         terminal:NO];
        [worker closeActiveWindowWithReason:
            @"floating-stable-contract-rejected"];
        return NO;
    }
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=floating-stable-contract-v121 contractRevision=183 bundle=%@ presentation=%@ committed=1 inputContractSatisfied=1 displayWorkspaceStable=1 liveSurfaceBinding=1 surfaceOwner=%ld surfacePhase=%ld displayWorkspace=%@ businessMutation=display-reflow-plus-input-reconciliation",
          record.bundleIdentifier ?: @"",
          MFSmallWindowPresentationName(committedPresentation),
          (long)worker.context.surfaceLease.owner,
          (long)worker.context.surfaceLease.transferPhase,
          stableContract[@"displayWorkspaceContract"] ?: @{});
    [worker recordReportEvent:@"floating-stable-contract-committed"
                      details:@{
        @"presentation": MFSmallWindowPresentationName(committedPresentation),
        @"contract": stableContract ?: @{}
    }
                     terminal:NO];
    [self commitNotificationRequestForWorker:worker];
    NSString *conversationIdentifier =
        worker.context.pendingNotificationConversationIdentifier;
    if (committedPresentation ==
            MFSmallWindowSessionPresentationLightweight &&
        conversationIdentifier.length > 0) {
        [self attemptNotificationConversationActivationForWorker:worker
                                                     opaqueHandle:
                conversationIdentifier
                                                        generation:
                worker.context.notificationConversationActivationGeneration
                                                           attempt:0];
    }
    worker.context.workspaceFullRetainedSession = nil;
    worker.context.pendingInitialPresentation =
        MFSmallWindowInitialPresentationLightweight;
    worker.context.pendingMiniAnchorSideValid = NO;
    MFOpenTimelineMark(@"committed");
    [self finishRouterTransitionForBundleIdentifier:record.bundleIdentifier
                                             reason:@"floating-owner-committed"];
    MFOpenTimelineMark(@"transition-finished");
    MFOpenTimelineFlush(@"landed");
    // activeOpenUsesSceneSurfaceHandoff is already cleared at floating-committed;
    // the route survives the whole open.
    if (worker.context.activeOpenRoute == MFSmallWindowOpenRouteExactOwnerHandoff) {
        // The hand-over presenter cannot host the keyboard; replace it now that
        // the window has landed, outside this commit's call stack.
        dispatch_async(dispatch_get_main_queue(), ^{
            [worker normalizeHandoffPresenterAfterLandingWithReason:
                @"floating-owner-committed"];
        });
    }
    return YES;
}

- (void)worker:(MFSmallWindowService *)worker
    didReachTerminalEvent:(NSString *)event {
    if (!self.isRootService || worker == nil || event.length == 0) {
        return;
    }
    NSString *bundleIdentifier = worker.context.bundleIdentifier;
    if ([self.admissionController.pendingRoleRequest[@"retiringContextIdentifier"]
            isEqualToString:worker.context.contextIdentifier] &&
        ![event isEqualToString:@"closed"] && ![event isEqualToString:@"closed-keepalive"]) {
        self.admissionController.pendingRoleRequest = nil;
    }

    [self finishNotificationRequestWithIdentifier:
        worker.context.notificationRequestIdentifier
        reason:event superseded:NO];
    MFSmallWindowSessionRecord *record =
        [self.routingComponent.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
    if (record == nil || record.sessionContext != worker.context ||
        [self.routingComponent bundleSessionForBundleIdentifier:bundleIdentifier] != worker) {
        if ([self.admissionController.pendingRoleRequest[@"retiringContextIdentifier"]
                isEqualToString:worker.context.contextIdentifier]) {
            self.admissionController.pendingRoleRequest = nil;
        }
        BOOL mappedWorkerIsExact =
            [self.routingComponent bundleSessionForBundleIdentifier:bundleIdentifier] == worker;
        BOOL ownsRouterTransition = self.admissionController.transitionInFlight &&
            [self.admissionController.transitionBundleIdentifier isEqualToString:
                bundleIdentifier] && mappedWorkerIsExact;
        BOOL ownsReplacementVictim = self.admissionController.transitionInFlight &&
            [self.admissionController.pendingInteractiveReplacementBundleIdentifier
                isEqualToString:bundleIdentifier] && mappedWorkerIsExact;
        if (ownsRouterTransition || ownsReplacementVictim) {
            if (record != nil && mappedWorkerIsExact) {
                [self.routingComponent.sessionRegistry removeRecord:record error:nil];
            }
            [self.routingComponent detachWorkerForBundleIdentifier:bundleIdentifier];
            if (ownsReplacementVictim) {
                self.admissionController.pendingInteractiveReplacementBundleIdentifier = nil;
                NSString *replacementBundleIdentifier =
                    self.admissionController.transitionBundleIdentifier ?: @"";
                if (self.admissionController.pendingOpenRequests.count > 0 &&
                    [self.admissionController.pendingOpenRequests.firstObject[@"internalReplacementReplay"] boolValue] &&
                    [self.admissionController.pendingOpenRequests.firstObject[@"bundleIdentifier"]
                        isEqualToString:replacementBundleIdentifier]) {
                    [self.admissionController.pendingOpenRequests removeObjectAtIndex:0];
                }
                [self finishRouterTransitionForBundleIdentifier:
                    replacementBundleIdentifier
                                                     reason:
                    @"replacement-victim-context-mismatch-failed-closed"];
            } else {
                [self finishRouterTransitionForBundleIdentifier:
                    bundleIdentifier
                                                     reason:
                    @"terminal-context-mismatch-failed-closed"];
            }
            return;
        }
        [self persistRootActiveSessionIndex];
        return;
    }
    BOOL keepaliveClosed = [event isEqualToString:@"closed-keepalive"];
    BOOL presentationClosed = keepaliveClosed ||
        [event isEqualToString:
            @"closed-system-background-failed-after-visual-detach"] ||
        [event isEqualToString:
            @"closed-keepalive-system-background-rejected-failed-closed"] ||
        [event isEqualToString:@"closed"] ||
        [event isEqualToString:@"close-failed"] ||
        [event isEqualToString:
            @"closed-owner-indeterminate-failed-closed"];
    BOOL fullscreenCommitted =
        [event isEqualToString:@"fullscreen-handoff-completed"];
    BOOL indeterminateFullscreenPresentationGone = [event isEqualToString:
        @"fullscreen-handoff-indeterminate-failed-closed"] ||
        [event isEqualToString:
            @"floating-open-aborted-owner-indeterminate-failed-closed"] ||
        [event isEqualToString:@"home-underlay-owner-release-timeout"] ||
        [event isEqualToString:@"surface-owner-release-rejected"];
    if (fullscreenCommitted) {
        NSError *error = nil;
        BOOL registryUpdated = [self.routingComponent.sessionRegistry updateRecord:record
            presentation:MFSmallWindowSessionPresentationNone
                   error:&error];
        if (registryUpdated) {
            record.workspaceFullRetained = YES;
        }
        record.coordinator = nil;
        record.presenter = nil;
        record.transitionInFlight = NO;
        worker.context.transitionInFlight = NO;
        // Workspace has exactly one visible Base owner.  Older fullscreen
        // records remain valid retained tasks, but they must leave the
        // presentation registry before this target can become the new Base.
        [self retireWorkspaceFullRecordsExceptBundleIdentifier:
                    bundleIdentifier
                                                     reason:
                    @"new-workspace-full-owner-committed"];
        NSDictionary<NSString *, id> *workspaceContract = nil;
        NSError *workspaceContractError = nil;
        BOOL workspaceStable = registryUpdated &&
            [self validateWorkspaceFullContractForWorker:worker
                                             diagnostics:&workspaceContract
                                                   error:&workspaceContractError];
        if (!workspaceStable) {
            NSLog(@"[MeiFlow] small-window router stage=workspace-full-contract-rejected bundle=%@ error=%@ contract=%@",
                  bundleIdentifier,
                  workspaceContractError ?: error,
                  workspaceContract ?: @{});
            [self retireWorkspaceFullRecordToBackgroundTask:record
                                                     reason:
                @"workspace-full-contract-rejected"];
            [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                     reason:
                @"workspace-full-contract-rejected"];
            return;
        }
        if ([self.admissionController.fullscreenTargetBundleIdentifier
                isEqualToString:bundleIdentifier]) {
            self.admissionController.fullscreenTargetBundleIdentifier = nil;
        }
        [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                 reason:event];
        return;
    }
    BOOL ownsPreparedFullscreen =
        [self.admissionController.fullscreenTargetBundleIdentifier isEqualToString:bundleIdentifier];
    if (ownsPreparedFullscreen && !fullscreenCommitted) {
        self.admissionController.fullscreenTargetBundleIdentifier = nil;
    }
    if (presentationClosed || indeterminateFullscreenPresentationGone) {
        [worker clearBootstrapUnderlayWithReason:
            @"presentation-closed"];
        if (keepaliveClosed || indeterminateFullscreenPresentationGone) {
            id<MFHostedSceneSession> retained =
                worker.context.workspaceFullRetainedSession ?:
                [worker.routingComponent retainedBackgroundTaskForBundleIdentifier:bundleIdentifier];
            NSString *retainedSceneToken = MFSmallWindowObjectToken(
                [retained respondsToSelector:@selector(sceneObject)] ?
                    retained.sceneObject : nil);
            NSString *retainedHandleToken = MFSmallWindowObjectToken(
                [retained respondsToSelector:@selector(sceneHandleObject)] ?
                    retained.sceneHandleObject : nil);
            NSString *retainedProcessToken =
                MFSmallWindowSessionProcessToken(retained);
            BOOL exactRetainedTask = retained != nil &&
                [retained.bundleIdentifier isEqualToString:bundleIdentifier] &&
                record.sceneToken.length > 0 &&
                record.handleToken.length > 0 &&
                record.processToken.length > 0 &&
                [record.sceneToken isEqualToString:retainedSceneToken] &&
                [record.handleToken isEqualToString:retainedHandleToken] &&
                [record.processToken isEqualToString:retainedProcessToken];
            if (exactRetainedTask) {
                [self.routingComponent setRetainedBackgroundTask:retained forBundleIdentifier:bundleIdentifier];
            } else {
                [self.routingComponent removeRetainedBackgroundTaskForBundleIdentifier:bundleIdentifier];
            }
        } else {
            [self.routingComponent removeRetainedBackgroundTaskForBundleIdentifier:bundleIdentifier];
        }
        NSError *removeError = nil;
        [self.routingComponent.sessionRegistry removeRecord:record error:&removeError];
        [self.routingComponent detachWorkerForBundleIdentifier:bundleIdentifier];
        worker.context.workspaceFullRetainedSession = nil;
        worker.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
            MFSmallWindowSurfaceOwnerNone,
            MFSmallWindowUnderlayPolicyHome
        );
        worker.context.transitionInFlight = NO;
        if ([self.admissionController.pendingInteractiveReplacementBundleIdentifier
                isEqualToString:bundleIdentifier]) {
            self.admissionController.pendingInteractiveReplacementBundleIdentifier = nil;
        }
        [self finishRouterTransitionForBundleIdentifier:
            self.admissionController.transitionBundleIdentifier ?: bundleIdentifier
                                                 reason:event];
        return;
    }
    if (record.isTransitionInFlight) {
        record.transitionInFlight = NO;
        worker.context.transitionInFlight = NO;
        if (record.presentation == MFSmallWindowSessionPresentationNone &&
            record.workspaceFullRetained) {
            NSDictionary<NSString *, id> *workspaceContract = nil;
            NSError *workspaceContractError = nil;
            BOOL workspaceStable =
                [self validateWorkspaceFullContractForWorker:worker
                                                 diagnostics:&workspaceContract
                                                       error:&workspaceContractError];
            if (!workspaceStable) {
                NSLog(@"[MeiFlow] small-window router stage=terminal-workspace-full-contract-rejected bundle=%@ event=%@ error=%@ contract=%@",
                      bundleIdentifier, event,
                      workspaceContractError, workspaceContract ?: @{});
                [self retireWorkspaceFullRecordToBackgroundTask:record
                                                         reason:
                    @"terminal-workspace-full-contract-rejected"];
            }
            [self finishRouterTransitionForBundleIdentifier:
                self.admissionController.transitionBundleIdentifier ?: bundleIdentifier
                                                     reason:event];
            return;
        }
        // Failed initial opens and failed interactive replacements must not
        // leave a half-admitted record or retry a destructive transition.
        if (record.presentation == MFSmallWindowSessionPresentationNone &&
            worker.context.coordinator == nil &&
            !record.workspaceFullRetained) {
            [worker clearBootstrapUnderlayWithReason:
                @"failed-initial-open"];
            NSError *removeError = nil;
            [self.routingComponent.sessionRegistry removeRecord:record error:&removeError];
            [self.routingComponent detachWorkerForBundleIdentifier:bundleIdentifier];
        }
        if ([self.admissionController.pendingInteractiveReplacementBundleIdentifier
                isEqualToString:bundleIdentifier]) {
            self.admissionController.pendingInteractiveReplacementBundleIdentifier = nil;
        }
        [self finishRouterTransitionForBundleIdentifier:
            self.admissionController.transitionBundleIdentifier ?: bundleIdentifier
                                                 reason:event];
        return;
    }
    [self persistRootActiveSessionIndex];
}
