- (void)handleLockStateDiagnosticNotification {
    NSAssert(NSThread.isMainThread,
             @"Lock-state diagnostics must run on the main thread.");
    self.lockStateDiagnosticSequence += 1;
    self.lockStateRecoveryDebounceGeneration += 1;
    NSUInteger sequence = self.lockStateDiagnosticSequence;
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
    uint32_t stateStatus = MFSmallWindowLockStateNotifyToken < 0 ?
        UINT32_MAX : notify_get_state(MFSmallWindowLockStateNotifyToken,
                                      &rawState);
    if (stateStatus == NOTIFY_STATUS_OK && sampleIndex == 0) {
        MFSystemOverlayObserveLockState(rawState == 0);
    }
    [self reconcileCameraAccessScope];
    MFSmallWindowSessionRecord *record = self.sessionRegistry.focusedRecord;
    MFSmallWindowService *worker = record == nil ? nil :
        self.workersByBundle[record.bundleIdentifier ?: @""];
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
          MFSmallWindowLockStateRegistrationStatus,
          MFSmallWindowLockStateNotifyToken >= 0,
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
        if (sampleIndex == 0 && !self.lockStateRecoveryInFlight &&
            self.lockStateRecoveryWitnessSequence != sequence) {
            self.pendingLockStateRecoveryWitnesses =
                [NSMutableArray array];
            MFSmallWindowSessionRecord *interactiveRecord =
                self.sessionRegistry.interactiveRecord;
            MFSmallWindowSessionRecord *mountedRecord =
                self.sessionRegistry.miniRecord;
            MFSmallWindowSessionRecord *edgeRecord = self.sessionRegistry.edgeHiddenRecord;
            MFSmallWindowSessionRecord *primaryRecord = interactiveRecord ?:
                mountedRecord ?: edgeRecord;
            MFSmallWindowService *primaryWorker = primaryRecord == nil ? nil :
                self.workersByBundle[primaryRecord.bundleIdentifier ?: @""];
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
            if (!self.lockStateRecoveryWitnessArmed) {
                [self promoteNextLockStateRecoveryWitnessForSequence:sequence];
            }
            NSLog(@"[MeiFlow] small-window lock-state stage=recovery-batch-armed sequence=%lu witnessCount=%lu interactivePresent=%d mountedPresent=%d allFloatingRolesEnumerated=1",
                  (unsigned long)sequence,
                  (unsigned long)(self.lockStateRecoveryWitnessArmed +
                      self.pendingLockStateRecoveryWitnesses.count),
                  interactiveRecord != nil,
                  mountedRecord != nil);
        }
    } else if (stateStatus == NOTIFY_STATUS_OK && rawState == 0 &&
               !self.lockStateRecoveryInFlight) {
        [self attemptLockStateRecoveryForSequence:sequence
                               debounceGeneration:
            self.lockStateRecoveryDebounceGeneration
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
    if (self.lockStateRecoveryInFlight ||
        (self.lockStateRecoveryWitnessArmed &&
         (self.lockStateRecoveryWitnessSequence == sequence ||
          self.lockStateRecoveryVisualFreezeActive))) {
        return;
    }
    BOOL replacedExistingWitness = self.lockStateRecoveryWitnessArmed;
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
    BOOL admitted = !self.routerTransitionInFlight &&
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
          self.routerTransitionInFlight,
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
    self.lockStateRecoveryWitnessArmed = YES;
    self.lockStateRecoveryWitnessSequence = sequence;
    self.lockStateRecoveryWitnessRecord = record;
    self.lockStateRecoveryWitnessWorker = worker;
    self.lockStateRecoveryWitnessContext = context;
    self.lockStateRecoveryWitnessCoordinator = coordinator;
    self.lockStateRecoveryWitnessSession = session;
    self.lockStateRecoveryWitnessRecordGeneration =
        record.operationGeneration;
    self.lockStateRecoveryWitnessCallbackGeneration =
        context.callbackGeneration;
    self.lockStateRecoveryWitnessRecordIdentifier =
        record.recordIdentifier ?: @"";
    self.lockStateRecoveryWitnessSessionIdentifier =
        session.sessionIdentifier ?: @"";
    self.lockStateRecoveryWitnessSceneToken =
        sessionSnapshot[@"sceneToken"] ?: @"";
    self.lockStateRecoveryWitnessHandleToken =
        sessionSnapshot[@"handleToken"] ?: @"";
    self.lockStateRecoveryWitnessProcessToken =
        MFSmallWindowSessionProcessToken(session);
    self.lockStateRecoveryWitnessRole =
        record == self.sessionRegistry.miniRecord ? @"mini" :
        (record == self.sessionRegistry.edgeHiddenRecord ? @"edge-hidden" : @"interactive");
    NSError *freezeError = nil;
    BOOL alreadyFrozen = self.lockStateRecoveryVisualFreezeActive;
    BOOL visualFrozen = alreadyFrozen;
    if (!visualFrozen) {
        visualFrozen = [context.presenter
            freezeClientSurfaceWithReason:@"lock-state-witness-armed"
                                    error:&freezeError];
        self.lockStateRecoveryVisualFreezeActive = visualFrozen;
    }
    if (visualFrozen) {
        self.lockStateRecoveryVisualFreezeSequence = sequence;
    }
    NSLog(@"[MeiFlow] small-window lock-state stage=visual-freeze-captured sequence=%lu role=%@ presentation=%@ success=%d alreadyFrozen=%d sceneToken=%@ handleToken=%@ processToken=%@ error=%@ inMemoryOnly=1 interactiveSnapshot=0",
          (unsigned long)sequence,
          self.lockStateRecoveryWitnessRole,
          MFSmallWindowPresentationName(record.presentation),
          visualFrozen,
          alreadyFrozen,
          self.lockStateRecoveryWitnessSceneToken,
          self.lockStateRecoveryWitnessHandleToken,
          self.lockStateRecoveryWitnessProcessToken,
          freezeError.localizedDescription ?: @"");
    NSLog(@"[MeiFlow] small-window lock-state stage=recovery-armed sequence=%lu role=%@ presentation=%@ recordGeneration=%lu callbackGeneration=%lu sessionToken=%@ sceneToken=%@ handleToken=%@ processToken=%@ stateSemanticsApplied=1 behaviorMutated=%d visualFreezeActive=%d",
          (unsigned long)sequence,
          self.lockStateRecoveryWitnessRole,
          MFSmallWindowPresentationName(record.presentation),
          (unsigned long)self.lockStateRecoveryWitnessRecordGeneration,
          (unsigned long)self.lockStateRecoveryWitnessCallbackGeneration,
          MFSmallWindowObjectToken(session),
          self.lockStateRecoveryWitnessSceneToken,
          self.lockStateRecoveryWitnessHandleToken,
          self.lockStateRecoveryWitnessProcessToken,
          visualFrozen,
          self.lockStateRecoveryVisualFreezeActive);
}

- (void)capturePendingLockStateRecoveryWitnessForSequence:
            (NSUInteger)sequence
                                                     record:
            (MFSmallWindowSessionRecord *)record
                                                       role:(NSString *)role {
    MFSmallWindowService *worker = record == nil ? nil :
        self.workersByBundle[record.bundleIdentifier ?: @""];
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
    BOOL admitted = !self.routerTransitionInFlight && identityAvailable &&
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
    if (self.pendingLockStateRecoveryWitnesses == nil) {
        self.pendingLockStateRecoveryWitnesses = [NSMutableArray array];
    }
    [self.pendingLockStateRecoveryWitnesses addObject:witness];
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
    if (self.pendingLockStateRecoveryWitnesses.count == 0) {
        return NO;
    }
    MFSmallWindowLockRecoveryWitness *witness =
        self.pendingLockStateRecoveryWitnesses.firstObject;
    [self.pendingLockStateRecoveryWitnesses removeObjectAtIndex:0];
    self.lockStateRecoveryWitnessArmed = YES;
    self.lockStateRecoveryWitnessSequence = witness.sequence;
    self.lockStateRecoveryWitnessRecord = witness.record;
    self.lockStateRecoveryWitnessWorker = witness.worker;
    self.lockStateRecoveryWitnessContext = witness.context;
    self.lockStateRecoveryWitnessCoordinator = witness.coordinator;
    self.lockStateRecoveryWitnessSession = witness.session;
    self.lockStateRecoveryWitnessRecordGeneration = witness.recordGeneration;
    self.lockStateRecoveryWitnessCallbackGeneration =
        witness.callbackGeneration;
    self.lockStateRecoveryWitnessRecordIdentifier =
        witness.recordIdentifier ?: @"";
    self.lockStateRecoveryWitnessSessionIdentifier =
        witness.sessionIdentifier ?: @"";
    self.lockStateRecoveryWitnessSceneToken = witness.sceneToken ?: @"";
    self.lockStateRecoveryWitnessHandleToken = witness.handleToken ?: @"";
    self.lockStateRecoveryWitnessProcessToken = witness.processToken ?: @"";
    self.lockStateRecoveryWitnessRole = witness.role ?: @"mounted";
    self.lockStateRecoveryVisualFreezeActive = witness.visualFrozen;
    self.lockStateRecoveryVisualFreezeSequence = witness.visualFrozen ?
        witness.sequence : 0;
    NSLog(@"[MeiFlow] small-window lock-state stage=recovery-role-activated sequence=%lu role=%@ presentation=%@ remainingWitnessCount=%lu visualFreezeActive=%d",
          (unsigned long)sequence,
          self.lockStateRecoveryWitnessRole,
          MFSmallWindowPresentationName(witness.presentation),
          (unsigned long)self.pendingLockStateRecoveryWitnesses.count,
          self.lockStateRecoveryVisualFreezeActive);
    return YES;
}

- (BOOL)advanceToNextLockStateRecoveryWitnessForSequence:
            (NSUInteger)sequence {
    if (![self promoteNextLockStateRecoveryWitnessForSequence:sequence]) {
        return NO;
    }
    [self attemptLockStateRecoveryForSequence:sequence
                           debounceGeneration:
        self.lockStateRecoveryDebounceGeneration
                                 finalAttempt:YES];
    return YES;
}

- (void)attemptLockStateRecoveryForSequence:(NSUInteger)sequence
                         debounceGeneration:(NSUInteger)debounceGeneration
                               finalAttempt:(BOOL)finalAttempt {
    NSAssert(NSThread.isMainThread,
             @"Lock-state recovery must run on the main thread.");
    uint64_t rawState = UINT64_MAX;
    uint32_t stateStatus = MFSmallWindowLockStateNotifyToken < 0 ?
        UINT32_MAX : notify_get_state(MFSmallWindowLockStateNotifyToken,
                                      &rawState);
    MFSmallWindowSessionRecord *record =
        self.lockStateRecoveryWitnessRecord ?:
            self.sessionRegistry.focusedRecord;
    MFSmallWindowService *worker = self.lockStateRecoveryWitnessWorker ?:
        (record == nil ? nil :
            self.workersByBundle[record.bundleIdentifier ?: @""]);
    MFSmallWindowSessionContext *context =
        self.lockStateRecoveryWitnessContext ?: worker.context;
    MFSmallWindowCoordinator *coordinator =
        self.lockStateRecoveryWitnessCoordinator ?: context.coordinator;
    id<MFHostedSceneSession> session = coordinator.activeSession;
    NSDictionary<NSString *, id> *sessionSnapshot =
        MFSmallWindowSessionDiagnostics(session);
    NSDictionary<NSString *, id> *readiness =
        [sessionSnapshot[@"presentationReadiness"]
            isKindOfClass:NSDictionary.class] ?
        sessionSnapshot[@"presentationReadiness"] : @{};
    BOOL debounceStable = debounceGeneration ==
        self.lockStateRecoveryDebounceGeneration &&
        sequence == self.lockStateDiagnosticSequence;
    BOOL rawUnlockStable = stateStatus == NOTIFY_STATUS_OK && rawState == 0;
    NSString *sharedLockRoute = nil;
    MFSystemLockStateResolution sharedLockState =
        MFResolveSystemLockState(&sharedLockRoute);
    BOOL explicitlyUnlocked = sharedLockState ==
        MFSystemLockStateResolutionUnlocked;
    BOOL exactObjectIdentity = self.lockStateRecoveryWitnessArmed &&
        record == self.lockStateRecoveryWitnessRecord &&
        worker == self.lockStateRecoveryWitnessWorker &&
        context == self.lockStateRecoveryWitnessContext &&
        coordinator == self.lockStateRecoveryWitnessCoordinator &&
        session == self.lockStateRecoveryWitnessSession;
    BOOL exactValueIdentity = exactObjectIdentity &&
        [record.recordIdentifier isEqualToString:
            self.lockStateRecoveryWitnessRecordIdentifier] &&
        [session.sessionIdentifier isEqualToString:
            self.lockStateRecoveryWitnessSessionIdentifier] &&
        [sessionSnapshot[@"sceneToken"] isEqualToString:
            self.lockStateRecoveryWitnessSceneToken] &&
        [sessionSnapshot[@"handleToken"] isEqualToString:
            self.lockStateRecoveryWitnessHandleToken] &&
        [MFSmallWindowSessionProcessToken(session) isEqualToString:
            self.lockStateRecoveryWitnessProcessToken];
    BOOL generationMatches = exactObjectIdentity &&
        record.operationGeneration ==
            self.lockStateRecoveryWitnessRecordGeneration &&
        context.callbackGeneration ==
            self.lockStateRecoveryWitnessCallbackGeneration;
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
    BOOL stateAllowsRebind = !self.routerTransitionInFlight && record != nil &&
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
    BOOL admitted = !self.lockStateRecoveryInFlight && debounceStable &&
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
          (unsigned long)self.lockStateRecoveryWitnessSequence,
          self.lockStateRecoveryWitnessRole ?: @"interactive",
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
          self.lockStateRecoveryInFlight,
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
            !self.lockStateRecoveryVisualFreezeActive ||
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
                self.lockStateRecoveryVisualFreezeActive = NO;
                self.lockStateRecoveryVisualFreezeSequence = 0;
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
                  self.lockStateRecoveryVisualFreezeActive);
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
                self.lockStateRecoveryVisualFreezeActive && !thawed;
            if (mustCloseFrozenVisual) {
                self.lockStateRecoveryVisualFreezeActive = NO;
                self.lockStateRecoveryVisualFreezeSequence = 0;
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

    self.lockStateRecoveryInFlight = YES;
    NSUInteger recoveryGeneration = ++self.lockStateRecoveryOperationGeneration;
    self.lockStateRecoveryWitnessArmed = NO;
    NSString *expectedSessionIdentifier =
        [self.lockStateRecoveryWitnessSessionIdentifier copy];
    NSString *expectedSceneToken =
        [self.lockStateRecoveryWitnessSceneToken copy];
    NSString *expectedHandleToken =
        [self.lockStateRecoveryWitnessHandleToken copy];
    NSString *expectedProcessToken =
        [self.lockStateRecoveryWitnessProcessToken copy];
    NSLog(@"[MeiFlow] small-window lock-state stage=recovery-started sequence=%lu role=%@ presentation=%@ sessionIdentifier=%@ sceneToken=%@ handleToken=%@ processToken=%@ immediateFromRawUnlock=1 oldVisibleDebounceMs=0 visualFreezeActive=%d sameSceneOnly=1 restartApp=0 createScene=0 behaviorMutated=1",
          (unsigned long)sequence,
          self.lockStateRecoveryWitnessRole ?: @"interactive",
          record == nil ? @"none" :
              MFSmallWindowPresentationName(record.presentation),
          expectedSessionIdentifier,
          expectedSceneToken,
          expectedHandleToken,
          expectedProcessToken,
          self.lockStateRecoveryVisualFreezeActive);
    __weak typeof(self) weakSelf = self;
    [coordinator rebindActiveSurfaceWithCompletion:^(NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || !self.lockStateRecoveryInFlight ||
            self.lockStateRecoveryOperationGeneration != recoveryGeneration) {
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
    if (!self.lockStateRecoveryVisualFreezeActive) {
        return YES;
    }
    MFSmallWindowShellPresenter *presenter = worker.context.presenter;
    NSError *resumeError = nil;
    BOOL resumed = presenter != nil &&
        [presenter resumeClientSurfaceWithReason:@"lock-recovery-live-ready"
                                           error:&resumeError];
    NSLog(@"[MeiFlow] small-window lock-state stage=visual-freeze-thawed success=%d role=%@ presentation=%@ reason=%@ freezeSequence=%lu bundle=%@ error=%@ liveInputRestored=%d",
          resumed,
          self.lockStateRecoveryWitnessRole ?: @"interactive",
          self.lockStateRecoveryWitnessRecord == nil ? @"none" :
              MFSmallWindowPresentationName(
                  self.lockStateRecoveryWitnessRecord.presentation),
          reason ?: @"",
          (unsigned long)self.lockStateRecoveryVisualFreezeSequence,
          worker.context.bundleIdentifier ?: @"",
          resumeError.localizedDescription ?: @"",
          resumed);
    if (resumed) {
        self.lockStateRecoveryVisualFreezeActive = NO;
        self.lockStateRecoveryVisualFreezeSequence = 0;
    }
    return resumed;
}

- (void)finishLockStateRecoveryForSequence:(NSUInteger)sequence
                                rebindError:(NSError *)rebindError
                                    attempt:(NSUInteger)attempt {
    NSAssert(NSThread.isMainThread,
             @"Lock recovery visual completion must run on main.");
    if (!self.lockStateRecoveryInFlight) return;
    MFSmallWindowSessionRecord *record =
        self.lockStateRecoveryWitnessRecord;
    MFSmallWindowService *worker = self.lockStateRecoveryWitnessWorker;
    MFSmallWindowSessionContext *context =
        self.lockStateRecoveryWitnessContext;
    MFSmallWindowCoordinator *coordinator =
        self.lockStateRecoveryWitnessCoordinator;
    id<MFHostedSceneSession> oldSession =
        self.lockStateRecoveryWitnessSession;
    if (record == nil || worker == nil || context == nil ||
        coordinator == nil || oldSession == nil) {
        self.lockStateRecoveryInFlight = NO;
        [self clearLockStateRecoveryWitness];
        if (![self advanceToNextLockStateRecoveryWitnessForSequence:
                sequence]) {
            [self drainPendingLauncherIntentForReason:
                @"lock-recovery-role-missing"];
        }
        return;
    }
    MFSmallWindowSessionRecord *liveRecord =
        [self.sessionRegistry recordForBundleIdentifier:
            record.bundleIdentifier ?: @""];
    MFSmallWindowService *liveWorker = liveRecord == nil ? nil :
        self.workersByBundle[liveRecord.bundleIdentifier ?: @""];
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
            self.lockStateRecoveryWitnessSceneToken] &&
        [liveSnapshot[@"handleToken"] isEqualToString:
            self.lockStateRecoveryWitnessHandleToken] &&
        [MFSmallWindowSessionProcessToken(liveSession) isEqualToString:
            self.lockStateRecoveryWitnessProcessToken];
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
        (self.lockStateRecoveryVisualFreezeActive ?
            [liveContext.presenter
                hasRecoverableFrozenSurfaceBindingForSession:liveSession
                                                 diagnostics:&binding] :
            [liveContext.presenter hasLiveSurfaceBindingForSession:liveSession
                                                       diagnostics:&binding]);
    BOOL readyToThaw = rebindError == nil && sameIdentityAfter &&
        explicitlyUnlocked && replacementReady && liveBinding;
    if (readyToThaw) {
        BOOL visualFreezeCoveredGap =
            self.lockStateRecoveryVisualFreezeActive;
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
              self.lockStateRecoveryWitnessRole ?: @"interactive",
              liveRecord == nil ? @"none" :
                  MFSmallWindowPresentationName(liveRecord.presentation),
              stable,
              sameIdentityAfter,
              liveSession == oldSession,
              sameSceneObjectAfter,
              sameHandleObjectAfter,
              self.lockStateRecoveryWitnessSessionIdentifier ?: @"",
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
        self.lockStateRecoveryInFlight = NO;
        if (!stable) {
            self.lockStateRecoveryVisualFreezeActive = NO;
            self.lockStateRecoveryVisualFreezeSequence = 0;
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
              self.lockStateRecoveryVisualFreezeActive);
        self.lockStateRecoveryInFlight = NO;
        [self clearLockStateRecoveryWitness];
        [self.pendingLockStateRecoveryWitnesses removeAllObjects];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleLockStateDiagnosticNotification];
        });
        return;
    }

    if (rebindError == nil && sameIdentityAfter && attempt < 6) {
        NSUInteger recoveryGeneration = self.lockStateRecoveryOperationGeneration;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
            (int64_t)(0.05 * NSEC_PER_SEC)),
            dispatch_get_main_queue(), ^{
            if (!self.lockStateRecoveryInFlight ||
                self.lockStateRecoveryOperationGeneration != recoveryGeneration) return;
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
          self.lockStateRecoveryVisualFreezeActive,
          rebindError.localizedDescription ?: @"");
    self.lockStateRecoveryInFlight = NO;
    self.lockStateRecoveryVisualFreezeActive = NO;
    self.lockStateRecoveryVisualFreezeSequence = 0;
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
    self.lockStateRecoveryOperationGeneration += 1;
    self.lockStateRecoveryWitnessArmed = NO;
    self.lockStateRecoveryWitnessSequence = 0;
    self.lockStateRecoveryWitnessRecord = nil;
    self.lockStateRecoveryWitnessWorker = nil;
    self.lockStateRecoveryWitnessContext = nil;
    self.lockStateRecoveryWitnessCoordinator = nil;
    self.lockStateRecoveryWitnessSession = nil;
    self.lockStateRecoveryWitnessRecordGeneration = 0;
    self.lockStateRecoveryWitnessCallbackGeneration = 0;
    self.lockStateRecoveryWitnessRecordIdentifier = @"";
    self.lockStateRecoveryWitnessSessionIdentifier = @"";
    self.lockStateRecoveryWitnessSceneToken = @"";
    self.lockStateRecoveryWitnessHandleToken = @"";
    self.lockStateRecoveryWitnessProcessToken = @"";
    self.lockStateRecoveryWitnessRole = @"";
}
