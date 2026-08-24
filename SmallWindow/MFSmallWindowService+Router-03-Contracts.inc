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
    if (!self.routerMode || worker == nil || worker.context == nil) {
        return;
    }
    MFSmallWindowSessionContext *context = worker.context;
    NSString *bundleIdentifier = context.bundleIdentifier;
    MFSmallWindowSessionRecord *record =
        [self.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
    if (record == nil || record.sessionContext != context ||
        self.workersByBundle[bundleIdentifier] != worker) {
        return;
    }
    NSIndexSet *pendingDestroyedIndexes =
        [self.pendingLockStateRecoveryWitnesses
            indexesOfObjectsPassingTest:
                ^BOOL(MFSmallWindowLockRecoveryWitness *witness,
                      NSUInteger index,
                      BOOL *stop) {
        (void)index;
        (void)stop;
        return witness.worker == worker;
    }];
    if (pendingDestroyedIndexes.count > 0) {
        [self.pendingLockStateRecoveryWitnesses
            removeObjectsAtIndexes:pendingDestroyedIndexes];
    }
    if (self.lockStateRecoveryWitnessWorker == worker) {
        self.lockStateRecoveryInFlight = NO;
        self.lockStateRecoveryVisualFreezeActive = NO;
        self.lockStateRecoveryVisualFreezeSequence = 0;
        [self clearLockStateRecoveryWitness];
        if (MFResolveSystemLockState(NULL) ==
                MFSystemLockStateResolutionUnlocked) {
            [self advanceToNextLockStateRecoveryWitnessForSequence:
                self.lockStateDiagnosticSequence];
        }
    }

    record.transitionInFlight = YES;
    context.transitionInFlight = YES;
    context.callbackGeneration += 1;
    context.surfaceReadinessGeneration += 1;
    context.surfaceTimelineGeneration += 1;
    context.ownerResolutionGeneration += 1;
    context.homeUnderlayGeneration += 1;
    context.workspaceHandoffGeneration += 1;
    context.closeOwnerGeneration += 1;
    context.ownerResolutionInFlight = NO;
    if (context.activeWorkspaceHandoff != nil) {
        [context.activeWorkspaceHandoff markRolledBackWithReason:
            @"exact-scene-destroyed"];
        context.activeWorkspaceHandoff = nil;
    }

    MFSmallWindowCoordinator *coordinator = context.coordinator;
    MFFlymeWindowShellPresenter *presenter = context.presenter;
    id<MFHostedSceneSession> session = coordinator.activeSession;
    [[MFSmallWindowTaskBridge sharedBridge] stopProtectingSession:session];
    // Remove the visible shell synchronously. Private presenter cleanup may
    // finish a moment later, but a destroyed Scene must never leave a black
    // interaction surface on screen.
    if (presenter != nil) {
        [presenter detachHostViewForRequest:coordinator.activeRequest];
    }

    BOOL ownedRouterTransition = self.routerTransitionInFlight &&
        [self.routerTransitionBundleIdentifier isEqualToString:bundleIdentifier];
    BOOL fulfilledPendingEviction =
        [self.pendingInteractiveReplacementBundleIdentifier
            isEqualToString:bundleIdentifier];
    NSString *routerTransitionToFinish = ownedRouterTransition ?
        bundleIdentifier : (fulfilledPendingEviction ?
            self.routerTransitionBundleIdentifier : nil);

    void (^finishInvalidation)(NSError *) = ^(NSError *cleanupError) {
        context.coordinator = nil;
        context.presenter = nil;
        context.transitionInFlight = NO;
        record.transitionInFlight = NO;
        [self.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
        [self.sessionRegistry removeRecord:record error:nil];
        [self.workersByBundle removeObjectForKey:bundleIdentifier];
        if (fulfilledPendingEviction) {
            self.pendingInteractiveReplacementBundleIdentifier = nil;
        }
        if ([self.fullscreenTargetBundleIdentifier isEqualToString:
                bundleIdentifier]) {
            self.fullscreenTargetBundleIdentifier = nil;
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
        if (routerTransitionToFinish.length > 0) {
            [self finishRouterTransitionForBundleIdentifier:
                routerTransitionToFinish reason:@"exact-scene-destroyed"];
        } else if (!self.routerTransitionInFlight) {
            [self.launcherController setHiddenForActiveWindow:NO];
            [self.launcherController setInputSuppressedForTransition:NO];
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
        [self.sessionRegistry recordForBundleIdentifier:
            context.bundleIdentifier];
    MFSmallWindowCoordinator *coordinator = context.coordinator;
    MFFlymeWindowShellPresenter *presenter = context.presenter;
    id<MFHostedSceneSession> session = coordinator.activeSession;

    MFSmallWindowState expectedState = MFSmallWindowStateClosed;
    MFFlymeWindowPresentationMode expectedMode =
        MFFlymeWindowPresentationModeDetached;
    MFFlymeWindowInputContract expectedInput =
        MFFlymeWindowInputContractNone;
    BOOL knownPresentation = YES;
    switch (presentation) {
        case MFSmallWindowSessionPresentationLightweight:
            expectedState = MFSmallWindowStateLightweight;
            expectedMode = MFFlymeWindowPresentationModeLightweight;
            expectedInput =
                MFFlymeWindowInputContractLightweightClientAndShell;
            break;
        case MFSmallWindowSessionPresentationMini:
            expectedState = MFSmallWindowStateMini;
            expectedMode = MFFlymeWindowPresentationModeMini;
            expectedInput = MFFlymeWindowInputContractMiniShield;
            break;
        case MFSmallWindowSessionPresentationEdgeHidden:
            expectedState = MFSmallWindowStateEdgeHidden;
            expectedMode = MFFlymeWindowPresentationModeEdgeHidden;
            expectedInput = MFFlymeWindowInputContractEdgeCapsule;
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
            [self.sessionRegistry validateStableRecord:record
                    expectedPresentation:presentation
                                   error:&registryError] :
            [self.sessionRegistry validateInvariantsWithError:&registryError]);
    BOOL contextStable = !requireSettled ||
        (!record.isTransitionInFlight && !context.isTransitionInFlight);
    BOOL identityStable = scene != nil && handle != nil &&
        processToken.length > 0 &&
        [record.sceneToken isEqualToString:sceneToken] &&
        [record.handleToken isEqualToString:handleToken] &&
        [record.processToken isEqualToString:processToken];
    BOOL leaseStable = context != nil &&
        MFSmallWindowSurfaceLeaseIsValid([context surfaceLeasePointer]) &&
        context.surfaceLease.owner ==
            MFSmallWindowSurfaceOwnerMeiFlowFloating &&
        context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseIdle &&
        [context.surfaceLeaseBundleIdentifier isEqualToString:
            context.bundleIdentifier];
    BOOL inputContractSatisfied = presenter != nil &&
        presenter.inputContractSatisfied;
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
        (!requireSettled || inputContractSatisfied);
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
    BOOL objectStable = self.routerMode && worker != nil && context != nil &&
        record != nil && record.sessionContext == context &&
        self.workersByBundle[context.bundleIdentifier] == worker &&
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
            MFFlymeWindowPresentationModeName(expectedMode),
        @"actualPresenterMode": presenter == nil ? @"missing" :
            MFFlymeWindowPresentationModeName(presenter.presentationMode),
        @"expectedInputContract": MFFlymeWindowInputContractName(expectedInput),
        @"actualInputContract": presenter == nil ? @"missing" :
            MFFlymeWindowInputContractName(presenter.inputContract),
        @"requireSettled": @(requireSettled),
        @"registryValid": @(registryValid),
        @"contextStable": @(contextStable),
        @"identityStable": @(identityStable),
        @"leaseStable": @(leaseStable),
        @"presenterStructureStable": @(presenterStructureStable),
        @"presenterStable": @(presenterStable),
        @"inputContractSatisfied": @(inputContractSatisfied),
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
    if (!self.routerMode || record == nil || record.isTransitionInFlight ||
        record.presentation != MFSmallWindowSessionPresentationNone ||
        !record.workspaceFullRetained) {
        return;
    }
    NSString *bundleIdentifier = record.bundleIdentifier ?: @"";
    MFSmallWindowService *worker = self.workersByBundle[bundleIdentifier];
    if (worker == nil || record.sessionContext != worker.context) {
        return;
    }
    MFSmallWindowSessionContext *context = worker.context;
    id<MFHostedSceneSession> retainedSession =
        context.workspaceFullRetainedSession ?:
        worker.retainedBackgroundTasks[bundleIdentifier] ?:
        self.retainedBackgroundTasks[bundleIdentifier];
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
    if (![self.sessionRegistry removeRecord:record error:&removeError]) {
        NSLog(@"[MeiFlow] small-window router stage=workspace-full-retire-rejected bundle=%@ reason=%@ error=%@",
              bundleIdentifier, reason ?: @"unknown", removeError);
        return;
    }
    if (exactRetainedTask) {
        self.retainedBackgroundTasks[bundleIdentifier] = retainedSession;
    } else {
        [self.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
    }
    context.workspaceFullRetainedSession = nil;
    context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
        MFSmallWindowSurfaceOwnerNone,
        MFSmallWindowUnderlayPolicyHome
    );
    context.transitionInFlight = NO;
    [worker.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
    if (self.workersByBundle[bundleIdentifier] == worker) {
        [self.workersByBundle removeObjectForKey:bundleIdentifier];
    }
    if ([self.fullscreenTargetBundleIdentifier isEqualToString:
            bundleIdentifier]) {
        self.fullscreenTargetBundleIdentifier = nil;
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
    if (!self.routerMode ||
        resolutionState == MFFrontmostApplicationResolutionStateUnresolved) {
        return;
    }
    for (MFSmallWindowSessionRecord *record in
            [self.sessionRegistry.records copy]) {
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
    if (!self.routerMode) {
        return;
    }
    for (MFSmallWindowSessionRecord *record in
            [self.sessionRegistry.records copy]) {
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
        [self.sessionRegistry recordForBundleIdentifier:
            bundleIdentifier];
    NSError *registryError = nil;
    BOOL registryValid = record != nil &&
        [self.sessionRegistry validateStableRecord:record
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
        (worker.retainedBackgroundTasks[bundleIdentifier] ?:
            self.retainedBackgroundTasks[bundleIdentifier]) : nil;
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
    BOOL objectStable = self.routerMode && worker != nil && context != nil &&
        record != nil && record.sessionContext == context &&
        self.workersByBundle[bundleIdentifier] == worker &&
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
    if (!self.routerMode || worker == nil || worker.context == nil) {
        return NO;
    }
    MFSmallWindowSessionRecord *record =
        [self.sessionRegistry recordForBundleIdentifier:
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
    if (![self.sessionRegistry updateRecord:record
                                presentation:presentation
                                       error:&registryError] ||
        ![self.sessionRegistry validateInvariantsWithError:&registryError] ||
        ![self validateFloatingContractForWorker:worker
                             expectedPresentation:presentation
                                  requireSettled:NO
                                      diagnostics:&contractDiagnostics
                                             error:&registryError]) {
        NSLog(@"[MeiFlow] small-window evidence stage=record-sync-contract-v121 bundle=%@ presentation=%@ registryValid=%d contextStable=%d identityStable=%d leaseStable=%d presenterStructureStable=%d presenterStable=%d inputContractSatisfied=%d surfaceBindingStable=%d liveSurfaceBinding=%d structuralBinding=%d objectStable=%d expectedCoordinator=%@ actualCoordinator=%@ expectedMode=%@ actualMode=%@ expectedInput=%@ actualInput=%@ hostRevealed=%d contextHostRevealed=%d recordTransition=%d contextTransition=%d surfaceOwner=%ld surfacePhase=%ld scene=%@ handle=%@ process=%@ registryError=%@ businessMutation=0",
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
    if (!self.routerMode || worker == nil ||
        self.routerTransitionInFlight) {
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
        [self.sessionRegistry recordForBundleIdentifier:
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
    self.routerTransitionInFlight = YES;
    self.routerTransitionBundleIdentifier = target.bundleIdentifier;
    self.routerTransitionGeneration += 1;
    self.routerTransitionRequiresGeneration = NO;
    self.fullscreenTargetBundleIdentifier = target.bundleIdentifier;
    target.transitionInFlight = YES;
    worker.context.transitionInFlight = YES;
    [self reconcileKeyboardExternalizationStateForReason:
        @"fullscreen-transition-started"];
    [self.launcherController setInputSuppressedForTransition:YES];
    return YES;
}

- (void)cancelPreparedFullscreenForWorker:(MFSmallWindowService *)worker
                                    reason:(NSString *)reason {
    if (!self.routerMode || worker == nil) {
        return;
    }
    MFSmallWindowSessionRecord *target =
        [self.sessionRegistry recordForBundleIdentifier:
            worker.context.bundleIdentifier];
    NSError *resumeError = nil;
    BOOL resumedIfNeeded = YES;
    if (worker.context.presenter.presentationMode ==
            MFFlymeWindowPresentationModeFrozenHandoff) {
        resumedIfNeeded = [worker.context.presenter
            resumeClientSurfaceWithReason:
                @"fullscreen-preparation-cancelled"
                                  error:&resumeError];
    }
    target.transitionInFlight = NO;
    worker.context.transitionInFlight = NO;
    if ([self.fullscreenTargetBundleIdentifier isEqualToString:
            worker.context.bundleIdentifier]) {
        self.fullscreenTargetBundleIdentifier = nil;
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

- (BOOL)workerDidCommitFloatingPresentation:(MFSmallWindowService *)worker {
    if (!self.routerMode || worker == nil) {
        return NO;
    }
    MFSmallWindowSessionRecord *record =
        [self.sessionRegistry recordForBundleIdentifier:
            worker.context.bundleIdentifier];
    if (record == nil || record.sessionContext != worker.context ||
        self.workersByBundle[record.bundleIdentifier] != worker) {
        [worker closeActiveWindowWithReason:@"registry-context-mismatch"];
        return NO;
    }
    MFSmallWindowSessionPresentation committedPresentation =
        worker.context.pendingInitialPresentation ==
            MFSmallWindowInitialPresentationMini ?
                MFSmallWindowSessionPresentationMini :
                MFSmallWindowSessionPresentationLightweight;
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
    [self.retainedBackgroundTasks removeObjectForKey:record.bundleIdentifier];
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
    // Recompute the exact UIKit hit/input ownership after the host has been
    // revealed and its final non-key z-order has been applied. The following
    // requireSettled=YES contract remains authoritative and still fails closed.
    [worker.context.presenter reconcileInteractionOwnership];
    record.workspaceFullRetained = NO;
    if ([self.fullscreenTargetBundleIdentifier isEqualToString:
            record.bundleIdentifier]) {
        self.fullscreenTargetBundleIdentifier = nil;
    }
    record.transitionInFlight = NO;
    worker.context.transitionInFlight = NO;
    NSError *focusError = nil;
    if (committedPresentation == MFSmallWindowSessionPresentationLightweight &&
        ![self.sessionRegistry markRecordFocused:record
                                           atDate:[NSDate date]
                                            error:&focusError]) {
        NSLog(@"[MeiFlow] small-window router stage=focus-commit-failed bundle=%@ error=%@",
              record.bundleIdentifier, focusError);
        [worker closeActiveWindowWithReason:@"registry-focus-commit-failed"];
        return NO;
    }
    NSDictionary<NSString *, id> *inputContract =
        [worker.context.presenter inputContractDiagnosticSnapshot] ?: @{};
    NSLog(@"[MeiFlow] small-window evidence stage=input-contract-state-v129 bundle=%@ presentation=%@ contract=%@ satisfied=%d hostRevealed=%d hostInput=%d shellInput=%d miniTargetEmpty=%d miniOwner=%d edgeReady=%d edgeCenterHit=%d doubleTapArmed=%d doubleTapOutsideContent=%d whiteBarPhysicalEdge=%@ whiteBarGeometrySpace=%@ localDoubleTapFrame=%@ outsidePassThrough=%d outsideCandidates=%lu ownedInteractionCandidates=%lu outsideFailurePoint=%@ outsideFailureHit=%@ neverKey=%d switcherOccluded=%d switcherApplied=%d normalWindowDelivery=%d windowVisualContract=%d overlayHidden=%d overlayAlpha=%.3f overlayInput=%d doubleTapFrame=%@ contentFrame=%@ businessMutation=owned-interaction-sample-exclusion",
          record.bundleIdentifier ?: @"",
          MFSmallWindowPresentationName(committedPresentation),
          inputContract[@"contract"] ?: @"",
          [inputContract[@"satisfied"] boolValue],
          [inputContract[@"hostRevealed"] boolValue],
          [inputContract[@"hostInteractionEnabled"] boolValue],
          [inputContract[@"shellInteractionEnabled"] boolValue],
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
        NSLog(@"[MeiFlow] small-window evidence stage=floating-stable-contract-v121 bundle=%@ presentation=%@ registryValid=%d contextStable=%d identityStable=%d leaseStable=%d presenterStructureStable=%d presenterStable=%d inputContractSatisfied=%d surfaceBindingStable=%d liveSurfaceBinding=%d structuralBinding=%d objectStable=%d recordTransition=%d contextTransition=%d surfaceOwner=%ld surfacePhase=%ld error=%@ businessMutation=input-reconciliation-only",
              record.bundleIdentifier ?: @"",
              MFSmallWindowPresentationName(committedPresentation),
              [stableContract[@"registryValid"] boolValue],
              [stableContract[@"contextStable"] boolValue],
              [stableContract[@"identityStable"] boolValue],
              [stableContract[@"leaseStable"] boolValue],
              [stableContract[@"presenterStructureStable"] boolValue],
              [stableContract[@"presenterStable"] boolValue],
              [stableContract[@"inputContractSatisfied"] boolValue],
              [stableContract[@"surfaceBindingStable"] boolValue],
              [stableContract[@"liveSurfaceBindingValid"] boolValue],
              [stableContract[@"structuralBindingValid"] boolValue],
              [stableContract[@"objectStable"] boolValue],
              [stableContract[@"recordTransitionInFlight"] boolValue],
              [stableContract[@"contextTransitionInFlight"] boolValue],
              (long)[stableContract[@"surfaceOwner"] integerValue],
              (long)[stableContract[@"surfaceTransferPhase"] integerValue],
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
    NSLog(@"[MeiFlow] small-window evidence stage=floating-stable-contract-v121 bundle=%@ presentation=%@ committed=1 inputContractSatisfied=1 liveSurfaceBinding=1 surfaceOwner=%ld surfacePhase=%ld businessMutation=input-reconciliation-only",
          record.bundleIdentifier ?: @"",
          MFSmallWindowPresentationName(committedPresentation),
          (long)worker.context.surfaceLease.owner,
          (long)worker.context.surfaceLease.transferPhase);
    [worker recordReportEvent:@"floating-stable-contract-committed"
                      details:@{
        @"presentation": MFSmallWindowPresentationName(committedPresentation),
        @"contract": stableContract ?: @{}
    }
                     terminal:NO];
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
    [self finishRouterTransitionForBundleIdentifier:record.bundleIdentifier
                                             reason:@"floating-owner-committed"];
    return YES;
}

- (void)worker:(MFSmallWindowService *)worker
    didReachTerminalEvent:(NSString *)event {
    if (!self.routerMode || worker == nil || event.length == 0) {
        return;
    }
    NSString *bundleIdentifier = worker.context.bundleIdentifier;
    MFSmallWindowSessionRecord *record =
        [self.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
    if (record == nil || record.sessionContext != worker.context ||
        self.workersByBundle[bundleIdentifier] != worker) {
        BOOL mappedWorkerIsExact =
            self.workersByBundle[bundleIdentifier] == worker;
        BOOL ownsRouterTransition = self.routerTransitionInFlight &&
            [self.routerTransitionBundleIdentifier isEqualToString:
                bundleIdentifier] && mappedWorkerIsExact;
        BOOL ownsReplacementVictim = self.routerTransitionInFlight &&
            [self.pendingInteractiveReplacementBundleIdentifier
                isEqualToString:bundleIdentifier] && mappedWorkerIsExact;
        if (ownsRouterTransition || ownsReplacementVictim) {
            if (record != nil && mappedWorkerIsExact) {
                [self.sessionRegistry removeRecord:record error:nil];
            }
            [self.workersByBundle removeObjectForKey:bundleIdentifier];
            if (ownsReplacementVictim) {
                self.pendingInteractiveReplacementBundleIdentifier = nil;
                NSString *replacementBundleIdentifier =
                    self.routerTransitionBundleIdentifier ?: @"";
                if (self.pendingOpenRequests.count > 0 &&
                    [self.pendingOpenRequests.firstObject[@"bundleIdentifier"]
                        isEqualToString:replacementBundleIdentifier]) {
                    [self.pendingOpenRequests removeObjectAtIndex:0];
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
    BOOL replacementCloseFailed = [event isEqualToString:
        @"close-failed-presentation-retained"] &&
        [self.pendingInteractiveReplacementBundleIdentifier
            isEqualToString:bundleIdentifier];
    if (replacementCloseFailed) {
        record.transitionInFlight = NO;
        worker.context.transitionInFlight = NO;
        self.pendingInteractiveReplacementBundleIdentifier = nil;
        NSString *replacementBundleIdentifier =
            self.routerTransitionBundleIdentifier ?: @"";
        if (self.pendingOpenRequests.count > 0) {
            NSDictionary<NSString *, id> *queued =
                self.pendingOpenRequests.firstObject;
            if ([queued[@"bundleIdentifier"] isEqualToString:
                    replacementBundleIdentifier]) {
                [self.pendingOpenRequests removeObjectAtIndex:0];
            }
        }
        [worker recordReportEvent:@"interactive-replacement-aborted"
                          details:@{
            @"replacementBundleIdentifier": replacementBundleIdentifier,
            @"reason": @"victim-presentation-release-failed",
            @"victimPresentationRetained": @YES
        }
                         terminal:NO];
        [self finishRouterTransitionForBundleIdentifier:
            replacementBundleIdentifier.length > 0 ?
                replacementBundleIdentifier : bundleIdentifier
                                                 reason:
            @"interactive-replacement-close-failed"];
        return;
    }
    if ([event isEqualToString:@"close-failed-presentation-retained"]) {
        record.transitionInFlight = NO;
        worker.context.transitionInFlight = NO;
        if (self.routerTransitionInFlight &&
            [self.routerTransitionBundleIdentifier isEqualToString:
                bundleIdentifier]) {
            [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                     reason:event];
        } else {
            [self persistRootActiveSessionIndex];
        }
        return;
    }
    if (fullscreenCommitted) {
        NSError *error = nil;
        BOOL registryUpdated = [self.sessionRegistry updateRecord:record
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
        if ([self.fullscreenTargetBundleIdentifier
                isEqualToString:bundleIdentifier]) {
            self.fullscreenTargetBundleIdentifier = nil;
        }
        [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                 reason:event];
        return;
    }
    BOOL ownsPreparedFullscreen =
        [self.fullscreenTargetBundleIdentifier isEqualToString:bundleIdentifier];
    if (ownsPreparedFullscreen && !fullscreenCommitted) {
        self.fullscreenTargetBundleIdentifier = nil;
    }
    if (presentationClosed || indeterminateFullscreenPresentationGone) {
        if (keepaliveClosed || indeterminateFullscreenPresentationGone) {
            id<MFHostedSceneSession> retained =
                worker.context.workspaceFullRetainedSession ?:
                worker.retainedBackgroundTasks[bundleIdentifier];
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
                self.retainedBackgroundTasks[bundleIdentifier] = retained;
            }
        }
        NSError *removeError = nil;
        [self.sessionRegistry removeRecord:record error:&removeError];
        [self.workersByBundle removeObjectForKey:bundleIdentifier];
        worker.context.workspaceFullRetainedSession = nil;
        worker.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
            MFSmallWindowSurfaceOwnerNone,
            MFSmallWindowUnderlayPolicyHome
        );
        [worker.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
        worker.context.transitionInFlight = NO;
        if ([self.pendingInteractiveReplacementBundleIdentifier
                isEqualToString:bundleIdentifier]) {
            self.pendingInteractiveReplacementBundleIdentifier = nil;
        }
        [self finishRouterTransitionForBundleIdentifier:
            self.routerTransitionBundleIdentifier ?: bundleIdentifier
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
                self.routerTransitionBundleIdentifier ?: bundleIdentifier
                                                     reason:event];
            return;
        }
        // Failed initial opens and failed interactive replacements must not
        // leave a half-admitted record or retry a destructive transition.
        if (record.presentation == MFSmallWindowSessionPresentationNone &&
            worker.context.coordinator == nil &&
            !record.workspaceFullRetained) {
            NSError *removeError = nil;
            [self.sessionRegistry removeRecord:record error:&removeError];
            [self.workersByBundle removeObjectForKey:bundleIdentifier];
        }
        if ([self.pendingInteractiveReplacementBundleIdentifier
                isEqualToString:bundleIdentifier]) {
            self.pendingInteractiveReplacementBundleIdentifier = nil;
        }
        [self finishRouterTransitionForBundleIdentifier:
            self.routerTransitionBundleIdentifier ?: bundleIdentifier
                                                 reason:event];
        return;
    }
    [self persistRootActiveSessionIndex];
}
