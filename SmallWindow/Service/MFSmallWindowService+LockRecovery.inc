// The dylib's one lock-state observer re-posts the change on the main thread
// (audit R28); the launcher re-reads its own preferences on the same notice.
- (void)handleSystemLockStateDidChangeNotification:(NSNotification *)notification {
    (void)notification;
    [self handleLockStateDiagnosticNotification];
}

- (void)handleLockStateDiagnosticNotification {
    NSAssert(NSThread.isMainThread,
             @"Lock-state diagnostics must run on the main thread.");
    self.routingComponent.lockStateDiagnosticSequence += 1;
    self.routingComponent.lockStateRecoveryDebounceGeneration += 1;
    NSUInteger sequence = self.routingComponent.lockStateDiagnosticSequence;
    [self captureLockStateDiagnosticSequence:sequence sampleIndex:0];
    for (NSUInteger sampleIndex = 1; sampleIndex <= 2; sampleIndex += 1) {
        NSTimeInterval delay = sampleIndex == 1 ? 0.25 : 0.75;
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)(delay * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [weakSelf captureLockStateDiagnosticSequence:sequence
                                              sampleIndex:sampleIndex];
        });
    }
}

- (void)captureLockStateDiagnosticSequence:(NSUInteger)sequence
                                sampleIndex:(NSUInteger)sampleIndex {
    NSAssert(NSThread.isMainThread,
             @"Lock-state diagnostic samples must run on the main thread.");
    uint64_t rawState = UINT64_MAX;
    uint32_t stateStatus = MFSystemLockStateReadRawState(&rawState);
    if (stateStatus == NOTIFY_STATUS_OK && sampleIndex == 0) {
        MFSystemOverlayObserveLockState(rawState == 0);
    }
    [self reconcileCameraAccessScope];
    MFSmallWindowSessionRecord *record = self.routingComponent.sessionRegistry.focusedRecord;
    MFSmallWindowService *worker = record == nil ? nil :
        [self.routingComponent serviceFacadeForBundleIdentifier:record.bundleIdentifier ?: @""];
    MFSmallWindowSessionContext *context = worker.context;
    MFSmallWindowCoordinator *coordinator = context.coordinator;
    id<MFHostedSceneSession> session = coordinator.activeSession;
    MFSmallWindowShellPresenter *presenter = context.presenter;
    NSDictionary<NSString *, id> *sessionSnapshot =
        MFSmallWindowSessionDiagnostics(session);
    NSDictionary<NSString *, id> *shellSnapshot = presenter == nil ? @{} :
        MFCompactShellDiagnostics([presenter diagnosticSnapshot]);
    NSDictionary<NSString *, id> *bindingSnapshot = presenter == nil ? @{} :
        MFCompactSurfaceBindingDiagnostics(
            [presenter surfaceBindingSnapshotForSession:session]);
    NSLog(@"[MeiFlow] small-window lock-state stage=sample sequence=%lu sampleIndex=%lu registrationStatus=%u tokenAvailable=%d stateStatus=%u rawState=%llu stateSemanticsApplied=1 behaviorMutated=0 recordPresent=%d bundle=%@ presentation=%@ recordTransition=%d recordGeneration=%lu workerPresent=%d coordinatorPresent=%d coordinatorState=%@ requestBundle=%@ sessionPresent=%d sessionToken=%@ sceneIdentifier=%@ sceneToken=%@ handleToken=%@ sessionPhase=%@ presentationReadiness=%@ shell=%@ surfaceBinding=%@",
          (unsigned long)sequence,
          (unsigned long)sampleIndex,
          MFSystemLockStateRegistrationStatus(),
          MFSystemLockStateTokenAvailable(),
          stateStatus,
          (unsigned long long)rawState,
          record != nil,
          record.bundleIdentifier ?: @"",
          record == nil ? @"none" :
              MFSmallWindowPresentationName(record.presentation),
          record.isTransitionInFlight,
          (unsigned long)record.operationGeneration,
          worker != nil,
          coordinator != nil,
          coordinator == nil ? @"none" :
              MFSmallWindowStateName(coordinator.state),
          coordinator.activeRequest.bundleIdentifier ?: @"",
          session != nil,
          MFSmallWindowObjectToken(session),
          sessionSnapshot[@"sceneIdentifier"] ?: @"",
          sessionSnapshot[@"sceneToken"] ?: @"",
          sessionSnapshot[@"handleToken"] ?: @"",
          sessionSnapshot[@"phase"] ?: @(-1),
          sessionSnapshot[@"presentationReadiness"] ?: @{},
          shellSnapshot,
          bindingSnapshot);
    if (stateStatus == NOTIFY_STATUS_OK && rawState == 1) {
        if (sampleIndex == 0 && !self.routingComponent.lockStateRecoveryInFlight &&
            self.routingComponent.lockStateRecoveryWitnessSequence != sequence) {
            [self.routingComponent.pendingLockStateRecoveryWitnesses removeAllObjects];
            MFSmallWindowSessionRecord *interactiveRecord =
                self.routingComponent.sessionRegistry.interactiveRecord;
            MFSmallWindowSessionRecord *mountedRecord =
                self.routingComponent.sessionRegistry.miniRecord;
            MFSmallWindowSessionRecord *edgeRecord = self.routingComponent.sessionRegistry.edgeHiddenRecord;
            MFSmallWindowSessionRecord *primaryRecord = interactiveRecord ?:
                mountedRecord ?: edgeRecord;
            MFSmallWindowService *primaryWorker = primaryRecord == nil ? nil :
                [self.routingComponent serviceFacadeForBundleIdentifier:primaryRecord.bundleIdentifier ?: @""];
            MFSmallWindowSessionContext *primaryContext =
                primaryWorker.context;
            MFSmallWindowCoordinator *primaryCoordinator =
                primaryContext.coordinator;
            id<MFHostedSceneSession> primarySession =
                primaryCoordinator.activeSession;
            NSDictionary<NSString *, id> *primarySnapshot =
                MFSmallWindowSessionDiagnostics(primarySession);
            [self armLockStateRecoveryWitnessForSequence:sequence
                                                  record:primaryRecord
                                                  worker:primaryWorker
                                                 context:primaryContext
                                             coordinator:primaryCoordinator
                                                 session:primarySession
                                         sessionSnapshot:primarySnapshot];
            if (mountedRecord != nil && mountedRecord != primaryRecord) {
                [self capturePendingLockStateRecoveryWitnessForSequence:
                    sequence record:mountedRecord role:@"mounted"];
            }
            if (edgeRecord != nil && edgeRecord != primaryRecord) {
                [self capturePendingLockStateRecoveryWitnessForSequence:
                    sequence record:edgeRecord role:@"edge-hidden"];
            }
            if (!self.routingComponent.lockStateRecoveryWitnessArmed) {
                [self promoteNextLockStateRecoveryWitnessForSequence:sequence];
            }
            NSLog(@"[MeiFlow] small-window lock-state stage=recovery-batch-armed sequence=%lu witnessCount=%lu interactivePresent=%d mountedPresent=%d allFloatingRolesEnumerated=1",
                  (unsigned long)sequence,
                  (unsigned long)(self.routingComponent.lockStateRecoveryWitnessArmed +
                      self.routingComponent.pendingLockStateRecoveryWitnesses.count),
                  interactiveRecord != nil,
                  mountedRecord != nil);
        }
    } else if (stateStatus == NOTIFY_STATUS_OK && rawState == 0 &&
               !self.routingComponent.lockStateRecoveryInFlight) {
        [self attemptLockStateRecoveryForSequence:sequence
                               debounceGeneration:
            self.routingComponent.lockStateRecoveryDebounceGeneration
                                     finalAttempt:sampleIndex == 2];
    }
}

- (void)armLockStateRecoveryWitnessForSequence:(NSUInteger)sequence
                                         record:(MFSmallWindowSessionRecord *)record
                                         worker:(MFSmallWindowService *)worker
                                        context:(MFSmallWindowSessionContext *)context
                                    coordinator:(MFSmallWindowCoordinator *)coordinator
                                        session:(id<MFHostedSceneSession>)session
                                sessionSnapshot:(NSDictionary<NSString *, id> *)sessionSnapshot {
    NSAssert(NSThread.isMainThread,
             @"Lock-state recovery witnesses must be armed on the main thread.");
    if (self.routingComponent.lockStateRecoveryInFlight ||
        (self.routingComponent.lockStateRecoveryWitnessArmed &&
         (self.routingComponent.lockStateRecoveryWitnessSequence == sequence ||
          self.routingComponent.lockStateRecoveryVisualFreezeActive))) {
        return;
    }
    BOOL replacedExistingWitness = self.routingComponent.lockStateRecoveryWitnessArmed;
    if (replacedExistingWitness) {
        [self clearLockStateRecoveryWitness];
    }
    NSDictionary<NSString *, id> *readiness =
        [sessionSnapshot[@"presentationReadiness"]
            isKindOfClass:NSDictionary.class] ?
        sessionSnapshot[@"presentationReadiness"] : @{};
    BOOL coordinatorStateAllowed = coordinator != nil &&
        (coordinator.state == MFSmallWindowStateLightweight ||
         coordinator.state == MFSmallWindowStateMini ||
         coordinator.state == MFSmallWindowStateEdgeHidden);
    BOOL presentationMatches = record != nil && coordinatorStateAllowed &&
        MFSmallWindowPresentationForCoordinatorState(coordinator.state) ==
            record.presentation;
    BOOL stableFloatingOwner = context != nil &&
        MFSmallWindowSurfaceLeaseIsValid([context surfaceLeasePointer]) &&
        context.surfaceLease.owner ==
            MFSmallWindowSurfaceOwnerMeiFlowFloating &&
        context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseIdle;
    BOOL identityAvailable = record != nil && worker != nil && context != nil &&
        coordinator != nil && session != nil &&
        record.recordIdentifier.length > 0 &&
        session.sessionIdentifier.length > 0 &&
        [sessionSnapshot[@"sceneToken"] isKindOfClass:NSString.class] &&
        [sessionSnapshot[@"sceneToken"] length] > 0 &&
        [sessionSnapshot[@"handleToken"] isKindOfClass:NSString.class] &&
        [sessionSnapshot[@"handleToken"] length] > 0 &&
        MFSmallWindowSessionProcessToken(session).length > 0;
    BOOL admitted = !self.admissionController.transitionInFlight &&
        identityAvailable && !record.isTransitionInFlight &&
        !context.isTransitionInFlight && presentationMatches &&
        coordinator.activeSession == session &&
        coordinator.activeRequest != nil &&
        [coordinator.activeRequest.bundleIdentifier isEqualToString:
            record.bundleIdentifier] &&
        session.phase == MFHostedSceneSessionPhaseReady &&
        [readiness[@"ready"] isKindOfClass:NSNumber.class] &&
        [readiness[@"ready"] boolValue] && stableFloatingOwner;
    NSLog(@"[MeiFlow] small-window lock-state stage=recovery-arm-evaluated sequence=%lu admitted=%d routerTransition=%d recordTransition=%d contextTransition=%d presentationMatches=%d sessionReady=%d surfaceReady=%d stableFloatingOwner=%d identityAvailable=%d behaviorMutated=0",
          (unsigned long)sequence,
          admitted,
          self.admissionController.transitionInFlight,
          record.isTransitionInFlight,
          context.isTransitionInFlight,
          presentationMatches,
          session.phase == MFHostedSceneSessionPhaseReady,
          [readiness[@"ready"] boolValue],
          stableFloatingOwner,
          identityAvailable);
    if (!admitted) {
        if (replacedExistingWitness) {
            [self drainPendingLauncherIntentForReason:
                @"lock-recovery-witness-replaced"];
        }
        return;
    }
    self.routingComponent.lockStateRecoveryWitnessArmed = YES;
    self.routingComponent.lockStateRecoveryWitnessSequence = sequence;
    self.routingComponent.lockStateRecoveryWitnessRecord = record;
    self.routingComponent.lockStateRecoveryWitnessWorker = worker.workerComponent;
    self.routingComponent.lockStateRecoveryWitnessContext = context;
    self.routingComponent.lockStateRecoveryWitnessCoordinator = coordinator;
    self.routingComponent.lockStateRecoveryWitnessSession = session;
    self.routingComponent.lockStateRecoveryWitnessRecordGeneration =
        record.operationGeneration;
    self.routingComponent.lockStateRecoveryWitnessCallbackGeneration =
        context.callbackGeneration;
    self.routingComponent.lockStateRecoveryWitnessRecordIdentifier =
        record.recordIdentifier ?: @"";
    self.routingComponent.lockStateRecoveryWitnessSessionIdentifier =
        session.sessionIdentifier ?: @"";
    self.routingComponent.lockStateRecoveryWitnessSceneToken =
        sessionSnapshot[@"sceneToken"] ?: @"";
    self.routingComponent.lockStateRecoveryWitnessHandleToken =
        sessionSnapshot[@"handleToken"] ?: @"";
    self.routingComponent.lockStateRecoveryWitnessProcessToken =
        MFSmallWindowSessionProcessToken(session);
    self.routingComponent.lockStateRecoveryWitnessRole =
        record == self.routingComponent.sessionRegistry.miniRecord ? @"mini" :
        (record == self.routingComponent.sessionRegistry.edgeHiddenRecord ? @"edge-hidden" : @"interactive");
    NSError *freezeError = nil;
    BOOL alreadyFrozen = self.routingComponent.lockStateRecoveryVisualFreezeActive;
    BOOL visualFrozen = alreadyFrozen;
    if (!visualFrozen) {
        visualFrozen = [context.presenter
            freezeClientSurfaceWithReason:@"lock-state-witness-armed"
                                    error:&freezeError];
        self.routingComponent.lockStateRecoveryVisualFreezeActive = visualFrozen;
    }
    if (visualFrozen) {
        self.routingComponent.lockStateRecoveryVisualFreezeSequence = sequence;
    }
    NSLog(@"[MeiFlow] small-window lock-state stage=visual-freeze-captured sequence=%lu role=%@ presentation=%@ success=%d alreadyFrozen=%d sceneToken=%@ handleToken=%@ processToken=%@ error=%@ inMemoryOnly=1 interactiveSnapshot=0",
          (unsigned long)sequence,
          self.routingComponent.lockStateRecoveryWitnessRole,
          MFSmallWindowPresentationName(record.presentation),
          visualFrozen,
          alreadyFrozen,
          self.routingComponent.lockStateRecoveryWitnessSceneToken,
          self.routingComponent.lockStateRecoveryWitnessHandleToken,
          self.routingComponent.lockStateRecoveryWitnessProcessToken,
          freezeError.localizedDescription ?: @"");
    NSLog(@"[MeiFlow] small-window lock-state stage=recovery-armed sequence=%lu role=%@ presentation=%@ recordGeneration=%lu callbackGeneration=%lu sessionToken=%@ sceneToken=%@ handleToken=%@ processToken=%@ stateSemanticsApplied=1 behaviorMutated=%d visualFreezeActive=%d",
          (unsigned long)sequence,
          self.routingComponent.lockStateRecoveryWitnessRole,
          MFSmallWindowPresentationName(record.presentation),
          (unsigned long)self.routingComponent.lockStateRecoveryWitnessRecordGeneration,
          (unsigned long)self.routingComponent.lockStateRecoveryWitnessCallbackGeneration,
          MFSmallWindowObjectToken(session),
          self.routingComponent.lockStateRecoveryWitnessSceneToken,
          self.routingComponent.lockStateRecoveryWitnessHandleToken,
          self.routingComponent.lockStateRecoveryWitnessProcessToken,
          visualFrozen,
          self.routingComponent.lockStateRecoveryVisualFreezeActive);
}

- (void)capturePendingLockStateRecoveryWitnessForSequence:
            (NSUInteger)sequence
                                                     record:
            (MFSmallWindowSessionRecord *)record
                                                       role:(NSString *)role {
    MFSmallWindowService *worker = record == nil ? nil :
        [self.routingComponent serviceFacadeForBundleIdentifier:record.bundleIdentifier ?: @""];
    MFSmallWindowSessionContext *context = worker.context;
    MFSmallWindowCoordinator *coordinator = context.coordinator;
    id<MFHostedSceneSession> session = coordinator.activeSession;
    NSDictionary<NSString *, id> *sessionSnapshot =
        MFSmallWindowSessionDiagnostics(session);
    NSDictionary<NSString *, id> *readiness =
        [sessionSnapshot[@"presentationReadiness"]
            isKindOfClass:NSDictionary.class] ?
        sessionSnapshot[@"presentationReadiness"] : @{};
    BOOL coordinatorStateAllowed = coordinator != nil &&
        (coordinator.state == MFSmallWindowStateLightweight ||
         coordinator.state == MFSmallWindowStateMini ||
         coordinator.state == MFSmallWindowStateEdgeHidden);
    BOOL presentationMatches = record != nil && coordinatorStateAllowed &&
        MFSmallWindowPresentationForCoordinatorState(coordinator.state) ==
            record.presentation;
    BOOL stableFloatingOwner = context != nil &&
        MFSmallWindowSurfaceLeaseIsValid([context surfaceLeasePointer]) &&
        context.surfaceLease.owner ==
            MFSmallWindowSurfaceOwnerMeiFlowFloating &&
        context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseIdle;
    BOOL identityAvailable = record != nil && worker != nil && context != nil &&
        coordinator != nil && session != nil &&
        record.recordIdentifier.length > 0 &&
        session.sessionIdentifier.length > 0 &&
        [sessionSnapshot[@"sceneToken"] isKindOfClass:NSString.class] &&
        [sessionSnapshot[@"sceneToken"] length] > 0 &&
        [sessionSnapshot[@"handleToken"] isKindOfClass:NSString.class] &&
        [sessionSnapshot[@"handleToken"] length] > 0 &&
        MFSmallWindowSessionProcessToken(session).length > 0;
    BOOL admitted = !self.admissionController.transitionInFlight && identityAvailable &&
        !record.isTransitionInFlight && !context.isTransitionInFlight &&
        presentationMatches && coordinator.activeSession == session &&
        coordinator.activeRequest != nil &&
        [coordinator.activeRequest.bundleIdentifier isEqualToString:
            record.bundleIdentifier] &&
        session.phase == MFHostedSceneSessionPhaseReady &&
        [readiness[@"ready"] boolValue] && stableFloatingOwner;
    NSLog(@"[MeiFlow] small-window lock-state stage=recovery-role-arm-evaluated sequence=%lu role=%@ presentation=%@ admitted=%d presentationMatches=%d sessionReady=%d surfaceReady=%d stableFloatingOwner=%d identityAvailable=%d behaviorMutated=0",
          (unsigned long)sequence,
          role ?: @"mounted",
          record == nil ? @"none" :
              MFSmallWindowPresentationName(record.presentation),
          admitted,
          presentationMatches,
          session.phase == MFHostedSceneSessionPhaseReady,
          [readiness[@"ready"] boolValue],
          stableFloatingOwner,
          identityAvailable);
    if (!admitted) {
        return;
    }

    NSError *freezeError = nil;
    BOOL visualFrozen = [context.presenter
        freezeClientSurfaceWithReason:@"lock-state-witness-armed"
                                error:&freezeError];
    MFSmallWindowLockRecoveryWitness *witness =
        [MFSmallWindowLockRecoveryWitness new];
    witness.record = record;
    witness.worker = worker;
    witness.context = context;
    witness.coordinator = coordinator;
    witness.session = session;
    witness.presentation = record.presentation;
    witness.role = role.length > 0 ? role : @"mounted";
    witness.sequence = sequence;
    witness.recordGeneration = record.operationGeneration;
    witness.callbackGeneration = context.callbackGeneration;
    witness.recordIdentifier = record.recordIdentifier ?: @"";
    witness.sessionIdentifier = session.sessionIdentifier ?: @"";
    witness.sceneToken = sessionSnapshot[@"sceneToken"] ?: @"";
    witness.handleToken = sessionSnapshot[@"handleToken"] ?: @"";
    witness.processToken = MFSmallWindowSessionProcessToken(session);
    witness.visualFrozen = visualFrozen;
    [self.routingComponent.pendingLockStateRecoveryWitnesses addObject:witness];
    NSLog(@"[MeiFlow] small-window lock-state stage=visual-freeze-captured sequence=%lu role=%@ presentation=%@ success=%d alreadyFrozen=0 sceneToken=%@ handleToken=%@ processToken=%@ error=%@ inMemoryOnly=1 interactiveSnapshot=0",
          (unsigned long)sequence,
          witness.role,
          MFSmallWindowPresentationName(witness.presentation),
          visualFrozen,
          witness.sceneToken,
          witness.handleToken,
          witness.processToken,
          freezeError.localizedDescription ?: @"");
}

- (BOOL)promoteNextLockStateRecoveryWitnessForSequence:
            (NSUInteger)sequence {
    if (self.routingComponent.pendingLockStateRecoveryWitnesses.count == 0) {
        return NO;
    }
    MFSmallWindowLockRecoveryWitness *witness =
        self.routingComponent.pendingLockStateRecoveryWitnesses.firstObject;
    [self.routingComponent.pendingLockStateRecoveryWitnesses removeObjectAtIndex:0];
    self.routingComponent.lockStateRecoveryWitnessArmed = YES;
    self.routingComponent.lockStateRecoveryWitnessSequence = witness.sequence;
    self.routingComponent.lockStateRecoveryWitnessRecord = witness.record;
    self.routingComponent.lockStateRecoveryWitnessWorker = witness.worker.workerComponent;
    self.routingComponent.lockStateRecoveryWitnessContext = witness.context;
    self.routingComponent.lockStateRecoveryWitnessCoordinator = witness.coordinator;
    self.routingComponent.lockStateRecoveryWitnessSession = witness.session;
    self.routingComponent.lockStateRecoveryWitnessRecordGeneration = witness.recordGeneration;
    self.routingComponent.lockStateRecoveryWitnessCallbackGeneration =
        witness.callbackGeneration;
    self.routingComponent.lockStateRecoveryWitnessRecordIdentifier =
        witness.recordIdentifier ?: @"";
    self.routingComponent.lockStateRecoveryWitnessSessionIdentifier =
        witness.sessionIdentifier ?: @"";
    self.routingComponent.lockStateRecoveryWitnessSceneToken = witness.sceneToken ?: @"";
    self.routingComponent.lockStateRecoveryWitnessHandleToken = witness.handleToken ?: @"";
    self.routingComponent.lockStateRecoveryWitnessProcessToken = witness.processToken ?: @"";
    self.routingComponent.lockStateRecoveryWitnessRole = witness.role ?: @"mounted";
    self.routingComponent.lockStateRecoveryVisualFreezeActive = witness.visualFrozen;
    self.routingComponent.lockStateRecoveryVisualFreezeSequence = witness.visualFrozen ?
        witness.sequence : 0;
    NSLog(@"[MeiFlow] small-window lock-state stage=recovery-role-activated sequence=%lu role=%@ presentation=%@ remainingWitnessCount=%lu visualFreezeActive=%d",
          (unsigned long)sequence,
          self.routingComponent.lockStateRecoveryWitnessRole,
          MFSmallWindowPresentationName(witness.presentation),
          (unsigned long)self.routingComponent.pendingLockStateRecoveryWitnesses.count,
          self.routingComponent.lockStateRecoveryVisualFreezeActive);
    return YES;
}

- (BOOL)advanceToNextLockStateRecoveryWitnessForSequence:
            (NSUInteger)sequence {
    if (![self promoteNextLockStateRecoveryWitnessForSequence:sequence]) {
        return NO;
    }
    [self attemptLockStateRecoveryForSequence:sequence
                           debounceGeneration:
        self.routingComponent.lockStateRecoveryDebounceGeneration
                                 finalAttempt:YES];
    return YES;
}

- (void)attemptLockStateRecoveryForSequence:(NSUInteger)sequence
                         debounceGeneration:(NSUInteger)debounceGeneration
                               finalAttempt:(BOOL)finalAttempt {
    NSAssert(NSThread.isMainThread,
             @"Lock-state recovery must run on the main thread.");
    uint64_t rawState = UINT64_MAX;
    uint32_t stateStatus = MFSystemLockStateReadRawState(&rawState);
    MFSmallWindowSessionRecord *record =
        self.routingComponent.lockStateRecoveryWitnessRecord ?:
            self.routingComponent.sessionRegistry.focusedRecord;
    MFSmallWindowService *worker = self.routingComponent.lockStateRecoveryWitnessWorker.serviceFacade ?:
        (record == nil ? nil :
            [self.routingComponent serviceFacadeForBundleIdentifier:record.bundleIdentifier ?: @""]);
    MFSmallWindowSessionContext *context =
        self.routingComponent.lockStateRecoveryWitnessContext ?: worker.context;
    MFSmallWindowCoordinator *coordinator =
        self.routingComponent.lockStateRecoveryWitnessCoordinator ?: context.coordinator;
    id<MFHostedSceneSession> session = coordinator.activeSession;
    NSDictionary<NSString *, id> *sessionSnapshot =
        MFSmallWindowSessionDiagnostics(session);
    NSDictionary<NSString *, id> *readiness =
        [sessionSnapshot[@"presentationReadiness"]
            isKindOfClass:NSDictionary.class] ?
        sessionSnapshot[@"presentationReadiness"] : @{};
    BOOL debounceStable = debounceGeneration ==
        self.routingComponent.lockStateRecoveryDebounceGeneration &&
        sequence == self.routingComponent.lockStateDiagnosticSequence;
    BOOL rawUnlockStable = stateStatus == NOTIFY_STATUS_OK && rawState == 0;
    NSString *sharedLockRoute = nil;
    MFSystemLockStateResolution sharedLockState =
        MFResolveSystemLockState(&sharedLockRoute);
    BOOL explicitlyUnlocked = sharedLockState ==
        MFSystemLockStateResolutionUnlocked;
    BOOL exactObjectIdentity = self.routingComponent.lockStateRecoveryWitnessArmed &&
        record == self.routingComponent.lockStateRecoveryWitnessRecord &&
        worker == self.routingComponent.lockStateRecoveryWitnessWorker.serviceFacade &&
        context == self.routingComponent.lockStateRecoveryWitnessContext &&
        coordinator == self.routingComponent.lockStateRecoveryWitnessCoordinator &&
        session == self.routingComponent.lockStateRecoveryWitnessSession;
    BOOL exactValueIdentity = exactObjectIdentity &&
        [record.recordIdentifier isEqualToString:
            self.routingComponent.lockStateRecoveryWitnessRecordIdentifier] &&
        [session.sessionIdentifier isEqualToString:
            self.routingComponent.lockStateRecoveryWitnessSessionIdentifier] &&
        [sessionSnapshot[@"sceneToken"] isEqualToString:
            self.routingComponent.lockStateRecoveryWitnessSceneToken] &&
        [sessionSnapshot[@"handleToken"] isEqualToString:
            self.routingComponent.lockStateRecoveryWitnessHandleToken] &&
        [MFSmallWindowSessionProcessToken(session) isEqualToString:
            self.routingComponent.lockStateRecoveryWitnessProcessToken];
    BOOL generationMatches = exactObjectIdentity &&
        record.operationGeneration ==
            self.routingComponent.lockStateRecoveryWitnessRecordGeneration &&
        context.callbackGeneration ==
            self.routingComponent.lockStateRecoveryWitnessCallbackGeneration;
    BOOL coordinatorStateAllowed = coordinator != nil &&
        (coordinator.state == MFSmallWindowStateLightweight ||
         coordinator.state == MFSmallWindowStateMini ||
         coordinator.state == MFSmallWindowStateEdgeHidden);
    BOOL presentationMatches = coordinatorStateAllowed && record != nil &&
        MFSmallWindowPresentationForCoordinatorState(coordinator.state) ==
            record.presentation;
    BOOL stableFloatingOwner = context != nil &&
        MFSmallWindowSurfaceLeaseIsValid([context surfaceLeasePointer]) &&
        context.surfaceLease.owner ==
            MFSmallWindowSurfaceOwnerMeiFlowFloating &&
        context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseIdle;
    BOOL stateAllowsRebind = !self.admissionController.transitionInFlight && record != nil &&
        !record.isTransitionInFlight && context != nil &&
        !context.isTransitionInFlight && coordinatorStateAllowed &&
        presentationMatches && session != nil &&
        session.phase == MFHostedSceneSessionPhaseReady &&
        coordinator.activeRequest != nil &&
        [coordinator.activeRequest.bundleIdentifier isEqualToString:
            record.bundleIdentifier] && stableFloatingOwner;
    BOOL readinessAuthoritativelyLost =
        MFSmallWindowLockRecoveryReadinessIsAuthoritativelyLost(readiness);
    BOOL readinessRequiresImmediateRebind =
        MFSmallWindowLockRecoveryReadinessRequiresImmediateRebind(readiness);
    BOOL readinessLost = readinessAuthoritativelyLost ||
        readinessRequiresImmediateRebind;
    BOOL admitted = !self.routingComponent.lockStateRecoveryInFlight && debounceStable &&
        rawUnlockStable && explicitlyUnlocked && exactValueIdentity &&
        generationMatches &&
        stateAllowsRebind && readinessLost;
    NSString *reason = admitted ? @"same-scene-rebind" :
        (!debounceStable ? @"debounce-superseded" :
        (!rawUnlockStable ? @"not-stably-unlocked" :
        (!explicitlyUnlocked ? @"shared-lock-not-unlocked" :
        (!exactValueIdentity ? @"identity-changed" :
        (!generationMatches ? @"generation-changed" :
        (!stateAllowsRebind ? @"state-or-owner-ineligible" :
        (!readinessLost ? @"surface-not-authoritatively-lost" :
         @"recovery-already-in-flight")))))));
    NSLog(@"[MeiFlow] small-window lock-state stage=recovery-evaluated sequence=%lu lockSequence=%lu role=%@ sampleZeroImmediate=1 finalAttempt=%d debounceStable=%d rawUnlockStable=%d explicitlyUnlocked=%d sharedLockRoute=%@ exactObjectIdentity=%d exactValueIdentity=%d generationMatches=%d stateAllowsRebind=%d readinessAuthoritativelyLost=%d readinessRequiresImmediateRebind=%d recoveryInFlight=%d admitted=%d reason=%@ recordGeneration=%lu callbackGeneration=%lu coordinatorState=%@ presentation=%@ readiness=%@ sameSceneOnly=1 behaviorMutated=0",
          (unsigned long)sequence,
          (unsigned long)self.routingComponent.lockStateRecoveryWitnessSequence,
          self.routingComponent.lockStateRecoveryWitnessRole ?: @"interactive",
          finalAttempt,
          debounceStable,
          rawUnlockStable,
          explicitlyUnlocked,
          sharedLockRoute ?: @"",
          exactObjectIdentity,
          exactValueIdentity,
          generationMatches,
          stateAllowsRebind,
          readinessAuthoritativelyLost,
          readinessRequiresImmediateRebind,
          self.routingComponent.lockStateRecoveryInFlight,
          admitted,
          reason,
          (unsigned long)record.operationGeneration,
          (unsigned long)context.callbackGeneration,
          coordinator == nil ? @"none" :
              MFSmallWindowStateName(coordinator.state),
          record == nil ? @"none" :
              MFSmallWindowPresentationName(record.presentation),
          readiness);
    if (!admitted) {
        BOOL stableIdentityState = exactValueIdentity && generationMatches &&
            stateAllowsRebind;
        NSDictionary<NSString *, id> *existingFrozenBinding = nil;
        BOOL existingReadinessLive = [readiness[@"ready"] boolValue] &&
            [readiness[@"presenterReady"] boolValue] &&
            [readiness[@"contentStateReadable"] boolValue] &&
            [readiness[@"contentState"] integerValue] == 2 &&
            [readiness[@"layerCount"] unsignedIntegerValue] > 0;
        BOOL existingBindingLive =
            !self.routingComponent.lockStateRecoveryVisualFreezeActive ||
            [context.presenter
                hasRecoverableFrozenSurfaceBindingForSession:session
                                                 diagnostics:
                    &existingFrozenBinding];
        BOOL canThawWithoutRebind = debounceStable && rawUnlockStable &&
            explicitlyUnlocked && stableIdentityState &&
            !readinessLost && existingReadinessLive && existingBindingLive &&
            finalAttempt;
        if (canThawWithoutRebind) {
            BOOL thawed = [self thawLockStateRecoveryVisualForWorker:worker
                                                              reason:
                @"surface-remained-live"];
            NSDictionary<NSString *, id> *contract = nil;
            NSError *contractError = nil;
            BOOL stable = thawed && [self validateFloatingContractForWorker:
                worker
                expectedPresentation:record.presentation
                requireSettled:YES
                diagnostics:&contract
                error:&contractError];
            NSLog(@"[MeiFlow] small-window lock-state stage=recovery-not-needed-live success=%d sequence=%lu thawed=%d binding=%@ contract=%@ error=%@",
                  stable,
                  (unsigned long)sequence,
                  thawed,
                  existingFrozenBinding ?: @{},
                  contract ?: @{},
                  contractError.localizedDescription ?: @"");
            [self clearLockStateRecoveryWitness];
            if (!stable) {
                self.routingComponent.lockStateRecoveryVisualFreezeActive = NO;
                self.routingComponent.lockStateRecoveryVisualFreezeSequence = 0;
                [self requestCloseWorker:worker
                                  reason:@"lock-recovery-live-thaw-failed"];
                if ([self advanceToNextLockStateRecoveryWitnessForSequence:
                        sequence]) {
                    return;
                }
                [self drainPendingLauncherIntentForReason:
                    @"lock-recovery-role-failed"];
                return;
            }
            if ([self advanceToNextLockStateRecoveryWitnessForSequence:
                    sequence]) {
                return;
            }
            [self drainPendingLauncherIntentForReason:
                @"lock-recovery-not-needed-live"];
            return;
        }
        BOOL awaitNextSample = debounceStable && rawUnlockStable &&
            stableIdentityState && !finalAttempt &&
            (!explicitlyUnlocked || !readinessLost);
        if (awaitNextSample) {
            NSLog(@"[MeiFlow] small-window lock-state stage=recovery-awaiting-readiness sequence=%lu finalAttempt=0 visualFreezeActive=%d",
                  (unsigned long)sequence,
                  self.routingComponent.lockStateRecoveryVisualFreezeActive);
            return;
        }
        if (debounceStable) {
            BOOL noRecoveryNeeded = rawUnlockStable &&
                explicitlyUnlocked && stableIdentityState &&
                !readinessLost;
            BOOL thawed = noRecoveryNeeded &&
                [self thawLockStateRecoveryVisualForWorker:worker
                                                    reason:
                    @"lock-recovery-not-needed"];
            BOOL mustCloseFrozenVisual =
                self.routingComponent.lockStateRecoveryVisualFreezeActive && !thawed;
            if (mustCloseFrozenVisual) {
                self.routingComponent.lockStateRecoveryVisualFreezeActive = NO;
                self.routingComponent.lockStateRecoveryVisualFreezeSequence = 0;
            }
            [self clearLockStateRecoveryWitness];
            if (mustCloseFrozenVisual && worker != nil) {
                [self requestCloseWorker:worker
                                  reason:@"lock-recovery-no-safe-thaw"];
                if ([self advanceToNextLockStateRecoveryWitnessForSequence:
                        sequence]) {
                    return;
                }
                [self drainPendingLauncherIntentForReason:
                    @"lock-recovery-role-failed"];
                return;
            }
            if ([self advanceToNextLockStateRecoveryWitnessForSequence:
                    sequence]) {
                return;
            }
            [self drainPendingLauncherIntentForReason:
                @"lock-recovery-not-needed"];
        }
        return;
    }

    self.routingComponent.lockStateRecoveryInFlight = YES;
    NSUInteger recoveryGeneration = ++self.routingComponent.lockStateRecoveryOperationGeneration;
    self.routingComponent.lockStateRecoveryWitnessArmed = NO;
    NSString *expectedSessionIdentifier =
        [self.routingComponent.lockStateRecoveryWitnessSessionIdentifier copy];
    NSString *expectedSceneToken =
        [self.routingComponent.lockStateRecoveryWitnessSceneToken copy];
    NSString *expectedHandleToken =
        [self.routingComponent.lockStateRecoveryWitnessHandleToken copy];
    NSString *expectedProcessToken =
        [self.routingComponent.lockStateRecoveryWitnessProcessToken copy];
    NSLog(@"[MeiFlow] small-window lock-state stage=recovery-started sequence=%lu role=%@ presentation=%@ sessionIdentifier=%@ sceneToken=%@ handleToken=%@ processToken=%@ immediateFromRawUnlock=1 oldVisibleDebounceMs=0 visualFreezeActive=%d sameSceneOnly=1 restartApp=0 createScene=0 behaviorMutated=1",
          (unsigned long)sequence,
          self.routingComponent.lockStateRecoveryWitnessRole ?: @"interactive",
          record == nil ? @"none" :
              MFSmallWindowPresentationName(record.presentation),
          expectedSessionIdentifier,
          expectedSceneToken,
          expectedHandleToken,
          expectedProcessToken,
          self.routingComponent.lockStateRecoveryVisualFreezeActive);
    __weak typeof(self) weakSelf = self;
    [coordinator rebindActiveSurfaceWithCompletion:^(NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || !self.routingComponent.lockStateRecoveryInFlight ||
            self.routingComponent.lockStateRecoveryOperationGeneration != recoveryGeneration) {
            return;
        }
        [self finishLockStateRecoveryForSequence:sequence
                                     rebindError:error
                                         attempt:0];
    }];
}

- (BOOL)thawLockStateRecoveryVisualForWorker:
            (MFSmallWindowService *)worker
                                         reason:(NSString *)reason {
    if (!self.routingComponent.lockStateRecoveryVisualFreezeActive) {
        return YES;
    }
    MFSmallWindowShellPresenter *presenter = worker.context.presenter;
    NSError *resumeError = nil;
    BOOL resumed = presenter != nil &&
        [presenter resumeClientSurfaceWithReason:@"lock-recovery-live-ready"
                                           error:&resumeError];
    NSLog(@"[MeiFlow] small-window lock-state stage=visual-freeze-thawed success=%d role=%@ presentation=%@ reason=%@ freezeSequence=%lu bundle=%@ error=%@ liveInputRestored=%d",
          resumed,
          self.routingComponent.lockStateRecoveryWitnessRole ?: @"interactive",
          self.routingComponent.lockStateRecoveryWitnessRecord == nil ? @"none" :
              MFSmallWindowPresentationName(
                  self.routingComponent.lockStateRecoveryWitnessRecord.presentation),
          reason ?: @"",
          (unsigned long)self.routingComponent.lockStateRecoveryVisualFreezeSequence,
          worker.context.bundleIdentifier ?: @"",
          resumeError.localizedDescription ?: @"",
          resumed);
    if (resumed) {
        self.routingComponent.lockStateRecoveryVisualFreezeActive = NO;
        self.routingComponent.lockStateRecoveryVisualFreezeSequence = 0;
    }
    return resumed;
}

- (void)finishLockStateRecoveryForSequence:(NSUInteger)sequence
                                rebindError:(NSError *)rebindError
                                    attempt:(NSUInteger)attempt {
    NSAssert(NSThread.isMainThread,
             @"Lock recovery visual completion must run on main.");
    if (!self.routingComponent.lockStateRecoveryInFlight) return;
    MFSmallWindowSessionRecord *record =
        self.routingComponent.lockStateRecoveryWitnessRecord;
    MFSmallWindowService *worker = self.routingComponent.lockStateRecoveryWitnessWorker.serviceFacade;
    MFSmallWindowSessionContext *context =
        self.routingComponent.lockStateRecoveryWitnessContext;
    MFSmallWindowCoordinator *coordinator =
        self.routingComponent.lockStateRecoveryWitnessCoordinator;
    id<MFHostedSceneSession> oldSession =
        self.routingComponent.lockStateRecoveryWitnessSession;
    if (record == nil || worker == nil || context == nil ||
        coordinator == nil || oldSession == nil) {
        self.routingComponent.lockStateRecoveryInFlight = NO;
        [self clearLockStateRecoveryWitness];
        if (![self advanceToNextLockStateRecoveryWitnessForSequence:
                sequence]) {
            [self drainPendingLauncherIntentForReason:
                @"lock-recovery-role-missing"];
        }
        return;
    }
    MFSmallWindowSessionRecord *liveRecord =
        [self.routingComponent.sessionRegistry recordForBundleIdentifier:
            record.bundleIdentifier ?: @""];
    MFSmallWindowService *liveWorker = liveRecord == nil ? nil :
        [self.routingComponent serviceFacadeForBundleIdentifier:liveRecord.bundleIdentifier ?: @""];
    MFSmallWindowSessionContext *liveContext = liveWorker.context;
    MFSmallWindowCoordinator *liveCoordinator = liveContext.coordinator;
    id<MFHostedSceneSession> liveSession = liveCoordinator.activeSession;
    NSDictionary<NSString *, id> *liveSnapshot =
        MFSmallWindowSessionDiagnostics(liveSession);
    NSDictionary<NSString *, id> *readiness =
        [liveSnapshot[@"presentationReadiness"]
            isKindOfClass:NSDictionary.class] ?
            liveSnapshot[@"presentationReadiness"] : @{};
    BOOL sameSceneObjectAfter =
        [liveSession respondsToSelector:@selector(sceneObject)] &&
        [oldSession respondsToSelector:@selector(sceneObject)] &&
        liveSession.sceneObject == oldSession.sceneObject;
    BOOL sameHandleObjectAfter =
        [liveSession respondsToSelector:@selector(sceneHandleObject)] &&
        [oldSession respondsToSelector:@selector(sceneHandleObject)] &&
        liveSession.sceneHandleObject == oldSession.sceneHandleObject;
    BOOL sameIdentityAfter = liveRecord == record &&
        liveWorker == worker && liveContext == context &&
        liveCoordinator == coordinator && liveSession != nil &&
        sameSceneObjectAfter && sameHandleObjectAfter &&
        [liveSnapshot[@"sceneToken"] isEqualToString:
            self.routingComponent.lockStateRecoveryWitnessSceneToken] &&
        [liveSnapshot[@"handleToken"] isEqualToString:
            self.routingComponent.lockStateRecoveryWitnessHandleToken] &&
        [MFSmallWindowSessionProcessToken(liveSession) isEqualToString:
            self.routingComponent.lockStateRecoveryWitnessProcessToken];
    NSString *lockRoute = nil;
    MFSystemLockStateResolution lockState =
        MFResolveSystemLockState(&lockRoute);
    BOOL explicitlyUnlocked = lockState ==
        MFSystemLockStateResolutionUnlocked;
    BOOL replacementReady = [readiness[@"ready"] boolValue] &&
        [readiness[@"presenterReady"] boolValue] &&
        [readiness[@"contentStateReadable"] boolValue] &&
        [readiness[@"contentState"] integerValue] == 2 &&
        [readiness[@"layerCount"] unsignedIntegerValue] > 0;
    NSDictionary<NSString *, id> *binding = nil;
    BOOL liveBinding = sameIdentityAfter &&
        (self.routingComponent.lockStateRecoveryVisualFreezeActive ?
            [liveContext.presenter
                hasRecoverableFrozenSurfaceBindingForSession:liveSession
                                                 diagnostics:&binding] :
            [liveContext.presenter hasLiveSurfaceBindingForSession:liveSession
                                                       diagnostics:&binding]);
    BOOL readyToThaw = rebindError == nil && sameIdentityAfter &&
        explicitlyUnlocked && replacementReady && liveBinding;
    if (readyToThaw) {
        BOOL visualFreezeCoveredGap =
            self.routingComponent.lockStateRecoveryVisualFreezeActive;
        BOOL thawed = [self thawLockStateRecoveryVisualForWorker:liveWorker
                                                          reason:
            @"replacement-live-ready"];
        NSDictionary<NSString *, id> *contract = nil;
        NSError *contractError = nil;
        BOOL stable = thawed && [self validateFloatingContractForWorker:
            liveWorker
            expectedPresentation:liveRecord.presentation
            requireSettled:YES
            diagnostics:&contract
            error:&contractError];
        NSLog(@"[MeiFlow] small-window lock-state stage=recovery-completed sequence=%lu role=%@ presentation=%@ success=%d sameIdentityAfter=%d sameSessionLease=%d sameSceneObject=%d sameHandleObject=%d previousSessionIdentifier=%@ sessionIdentifier=%@ sceneToken=%@ handleToken=%@ processToken=%@ readiness=%@ liveBinding=%d binding=%@ thawed=%d stableAfterThaw=%d contract=%@ error=%@ contractError=%@ ownerResumeUsed=1 immediateFromRawUnlock=1 visualFreezeCoveredGap=%d sameSceneOnly=1 restartApp=0 createScene=0 behaviorMutated=1",
              (unsigned long)sequence,
              self.routingComponent.lockStateRecoveryWitnessRole ?: @"interactive",
              liveRecord == nil ? @"none" :
                  MFSmallWindowPresentationName(liveRecord.presentation),
              stable,
              sameIdentityAfter,
              liveSession == oldSession,
              sameSceneObjectAfter,
              sameHandleObjectAfter,
              self.routingComponent.lockStateRecoveryWitnessSessionIdentifier ?: @"",
              liveSession.sessionIdentifier ?: @"",
              liveSnapshot[@"sceneToken"] ?: @"",
              liveSnapshot[@"handleToken"] ?: @"",
              MFSmallWindowSessionProcessToken(liveSession),
              readiness,
              liveBinding,
              binding ?: @{},
              thawed,
              stable,
              contract ?: @{},
              rebindError.localizedDescription ?: @"",
              contractError.localizedDescription ?: @"",
              visualFreezeCoveredGap);
        self.routingComponent.lockStateRecoveryInFlight = NO;
        if (!stable) {
            self.routingComponent.lockStateRecoveryVisualFreezeActive = NO;
            self.routingComponent.lockStateRecoveryVisualFreezeSequence = 0;
            [self clearLockStateRecoveryWitness];
            [self requestCloseWorker:liveWorker
                              reason:@"lock-recovery-thaw-contract-failed"];
            if ([self advanceToNextLockStateRecoveryWitnessForSequence:
                    sequence]) {
                return;
            }
            [self drainPendingLauncherIntentForReason:
                @"lock-recovery-role-failed"];
            return;
        }
        [self clearLockStateRecoveryWitness];
        if ([self advanceToNextLockStateRecoveryWitnessForSequence:
                sequence]) {
            return;
        }
        [self drainPendingLauncherIntentForReason:
            @"lock-recovery-completed"];
        return;
    }

    if (!explicitlyUnlocked) {
        NSLog(@"[MeiFlow] small-window lock-state stage=recovery-relocked sequence=%lu attempt=%lu lockState=%@ lockRoute=%@ visualFreezeActive=%d revealIssued=0",
              (unsigned long)sequence,
              (unsigned long)attempt,
              MFSystemLockStateResolutionName(lockState),
              lockRoute ?: @"",
              self.routingComponent.lockStateRecoveryVisualFreezeActive);
        self.routingComponent.lockStateRecoveryInFlight = NO;
        [self clearLockStateRecoveryWitness];
        [self.routingComponent.pendingLockStateRecoveryWitnesses removeAllObjects];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleLockStateDiagnosticNotification];
        });
        return;
    }

    if (rebindError == nil && sameIdentityAfter && attempt < 6) {
        NSUInteger recoveryGeneration = self.routingComponent.lockStateRecoveryOperationGeneration;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
            (int64_t)(0.05 * NSEC_PER_SEC)),
            dispatch_get_main_queue(), ^{
            if (!self.routingComponent.lockStateRecoveryInFlight ||
                self.routingComponent.lockStateRecoveryOperationGeneration != recoveryGeneration) return;
            [self finishLockStateRecoveryForSequence:sequence
                                         rebindError:nil
                                             attempt:attempt + 1];
        });
        return;
    }

    NSLog(@"[MeiFlow] small-window lock-state stage=recovery-live-timeout sequence=%lu attempts=%lu sameIdentityAfter=%d replacementReady=%d liveBinding=%d visualFreezeActive=%d error=%@ staticSnapshotInteractive=0 failClosedClose=1",
          (unsigned long)sequence,
          (unsigned long)(attempt + 1),
          sameIdentityAfter,
          replacementReady,
          liveBinding,
          self.routingComponent.lockStateRecoveryVisualFreezeActive,
          rebindError.localizedDescription ?: @"");
    self.routingComponent.lockStateRecoveryInFlight = NO;
    self.routingComponent.lockStateRecoveryVisualFreezeActive = NO;
    self.routingComponent.lockStateRecoveryVisualFreezeSequence = 0;
    [self clearLockStateRecoveryWitness];
    if (liveWorker != nil) {
        [self requestCloseWorker:liveWorker
                          reason:@"lock-recovery-live-timeout"];
    }
    if ([self advanceToNextLockStateRecoveryWitnessForSequence:sequence]) {
        return;
    }
    [self drainPendingLauncherIntentForReason:
        @"lock-recovery-role-failed"];
}

- (void)clearLockStateRecoveryWitness {
    // One lock/unlock batch may recover several windows. Its sequence cannot
    // distinguish a retired window's completion from the next window's work.
    self.routingComponent.lockStateRecoveryOperationGeneration += 1;
    self.routingComponent.lockStateRecoveryWitnessArmed = NO;
    self.routingComponent.lockStateRecoveryWitnessSequence = 0;
    self.routingComponent.lockStateRecoveryWitnessRecord = nil;
    self.routingComponent.lockStateRecoveryWitnessWorker = nil;
    self.routingComponent.lockStateRecoveryWitnessContext = nil;
    self.routingComponent.lockStateRecoveryWitnessCoordinator = nil;
    self.routingComponent.lockStateRecoveryWitnessSession = nil;
    self.routingComponent.lockStateRecoveryWitnessRecordGeneration = 0;
    self.routingComponent.lockStateRecoveryWitnessCallbackGeneration = 0;
    self.routingComponent.lockStateRecoveryWitnessRecordIdentifier = @"";
    self.routingComponent.lockStateRecoveryWitnessSessionIdentifier = @"";
    self.routingComponent.lockStateRecoveryWitnessSceneToken = @"";
    self.routingComponent.lockStateRecoveryWitnessHandleToken = @"";
    self.routingComponent.lockStateRecoveryWitnessProcessToken = @"";
    self.routingComponent.lockStateRecoveryWitnessRole = @"";
}
