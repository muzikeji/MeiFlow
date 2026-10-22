- (void)persistActiveReport {
    [self persistActiveReportTerminal:NO];
}

- (void)persistActiveReportTerminal:(BOOL)terminal {
    if (self.context.activeReport == nil || self.context.activeReportTerminal) {
        return;
    }
    self.context.activeReport[@"events"] = [self.context.activeReportEvents copy] ?: @[];
    self.context.activeReport[@"surfaceTimelineSamples"] =
        [self.context.surfaceTimelineSamples copy] ?: @[];
    self.context.activeReport[@"surfaceLease"] = MFSmallWindowSurfaceLeaseSnapshot(
        [self.context surfaceLeasePointer],
        self.context.surfaceLeaseBundleIdentifier
    );
    self.context.activeReport[@"openTransaction"] = [self.context.openTransaction
        diagnosticSnapshotAtDate:[NSDate date]];
    NSDictionary<NSString *, id> *snapshot = [self.context.activeReport copy];
    if (terminal) {
        // Terminal worker reports remain the durable per-request history.
        // The root index is enqueued after router state is mutated, so this
        // temporary current write is deterministically replaced on the same
        // serial ReportStore queue.
        [self.routingComponent.reportStore enqueueReport:snapshot terminal:YES];
    } else {
        [self requestRootActiveSessionIndexPersist];
    }
}

- (void)requestRootActiveSessionIndexPersist {
    [MFBarrageEventBridge refreshFullscreenEligibility];
    [self reconcileCameraAccessScope];
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    if (root == nil) {
        return;
    }
    if (![NSThread isMainThread]) {
        __weak MFSmallWindowService *weakRoot = root;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakRoot requestRootActiveSessionIndexPersist];
        });
        return;
    }
    if (root.routingComponent.rootActiveSessionIndexPersistScheduled) {
        return;
    }
    root.routingComponent.rootActiveSessionIndexPersistScheduled = YES;
    root.routingComponent.rootActiveSessionIndexPersistGeneration += 1;
    NSUInteger generation =
        root.routingComponent.rootActiveSessionIndexPersistGeneration;
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MFRootActiveSessionIndexPersistCoalescingInterval *
                  NSEC_PER_SEC)
    ), dispatch_get_main_queue(), ^{
        if (!root.routingComponent.rootActiveSessionIndexPersistScheduled ||
            root.routingComponent.rootActiveSessionIndexPersistGeneration != generation) {
            return;
        }
        root.routingComponent.rootActiveSessionIndexPersistScheduled = NO;
        [root persistRootActiveSessionIndex];
    });
}

- (NSDictionary<NSString *, id> *)compactActiveSessionEntryForRecord:
        (MFSmallWindowSessionRecord *)record {
    MFSmallWindowService *worker = [self.routingComponent serviceFacadeForBundleIdentifier:record.bundleIdentifier];
    MFSmallWindowSessionContext *context = worker.context;
    MFSmallWindowCoordinator *coordinator = context.coordinator;
    MFSmallWindowSurfaceLease lease = context == nil ?
        MFSmallWindowSurfaceLeaseMake(
            MFSmallWindowSurfaceOwnerNone,
            MFSmallWindowUnderlayPolicyPreserveCurrentApp
        ) : context.surfaceLease;
    NSDictionary<NSString *, id> *openSnapshot = context == nil ? @{} :
        [context.openTransaction diagnosticSnapshotAtDate:[NSDate date]];
    NSDictionary<NSString *, id> *handoffSnapshot =
        context.activeWorkspaceHandoff == nil ? @{} :
            [context.activeWorkspaceHandoff diagnosticSnapshot];
    NSDictionary<NSString *, id> *activeReport =
        [context.activeReport isKindOfClass:NSDictionary.class] ?
            context.activeReport : @{};
    NSArray<NSDictionary<NSString *, id> *> *events =
        [context.activeReportEvents isKindOfClass:NSArray.class] ?
            context.activeReportEvents : @[];
    NSDictionary<NSString *, id> *presenterSummary = context.presenter == nil ?
        @{} : MFCompactShellDiagnostics(
            [context.presenter diagnosticSnapshot]);

    NSMutableDictionary<NSString *, id> *activeReportSummary =
        [NSMutableDictionary dictionaryWithDictionary:@{
            @"requestIdentifier":
                [activeReport[@"requestIdentifier"] isKindOfClass:NSString.class] ?
                    activeReport[@"requestIdentifier"] : @"",
            @"status": [activeReport[@"status"] isKindOfClass:NSString.class] ?
                activeReport[@"status"] : @"",
            @"source": [activeReport[@"source"] isKindOfClass:NSString.class] ?
                activeReport[@"source"] : @"",
            @"terminal": @(context == nil || context.activeReportTerminal),
            @"eventCount": @(events.count),
            @"events": MFCompactReportEventTail(events)
        }];
    if ([activeReport[@"startedAt"] isKindOfClass:NSDate.class]) {
        activeReportSummary[@"startedAt"] = activeReport[@"startedAt"];
    }

    NSMutableDictionary<NSString *, id> *openSummary =
        [NSMutableDictionary dictionary];
    for (NSString *key in @[
            @"token", @"generation", @"state", @"inFlight", @"terminal",
            @"deadlineExpired", @"terminalReason", @"startedAt", @"deadline",
            @"finishedAt"
        ]) {
        if (openSnapshot[key] != nil) {
            openSummary[key] = openSnapshot[key];
        }
    }
    NSMutableDictionary<NSString *, id> *handoffSummary =
        [NSMutableDictionary dictionary];
    for (NSString *key in @[
            @"handoffIdentifier", @"generation", @"direction", @"phase",
            @"sourceBundleIdentifier", @"targetBundleIdentifier",
            @"expectedSceneIdentifier", @"expectedSceneToken",
            @"expectedHandleToken", @"expectedClientProcessToken",
            @"workspaceRouteObserved", @"frontDisplayTransitionObserved",
            @"rollbackReason", @"startedAt", @"finishedAt"
        ]) {
        if (handoffSnapshot[key] != nil) {
            handoffSummary[key] = handoffSnapshot[key];
        }
    }

    return @{
        @"record": @{
            @"bundleIdentifier": record.bundleIdentifier ?: @"",
            @"recordIdentifier": record.recordIdentifier ?: @"",
            @"presentation": MFSmallWindowPresentationName(record.presentation),
            @"presentationValue": @(record.presentation),
            @"workspaceFullRetained": @(record.workspaceFullRetained),
            @"transitionInFlight": @(record.isTransitionInFlight),
            @"focusSequence": @(record.focusSequence),
            @"operationGeneration": @(record.operationGeneration),
            @"processToken": record.processToken ?: @"",
            @"sceneToken": record.sceneToken ?: @"",
            @"handleToken": record.handleToken ?: @"",
            @"underlayBundleIdentifier":
                record.underlayBundleIdentifier ?: @""
        },
        @"context": @{
            @"contextIdentifier": context.contextIdentifier ?: @"",
            @"transitionInFlight": @(context.isTransitionInFlight),
            @"generations": @{
                @"callback": @(context.callbackGeneration),
                @"surfaceLease": @(context.surfaceLeaseGeneration),
                @"surfaceReadiness": @(context.surfaceReadinessGeneration),
                @"surfaceTimeline": @(context.surfaceTimelineGeneration),
                @"ownerResolution": @(context.ownerResolutionGeneration),
                @"underlayHandoff": @(context.underlayHandoffGeneration),
                @"workspaceOpen": @(context.workspaceOpenGeneration),
                @"workspaceHandoff": @(context.workspaceHandoffGeneration),
                @"closeOwner": @(context.closeOwnerGeneration),
                @"startupCover": @0
            }
        },
        @"coordinator": @{
            @"state": MFSmallWindowStateName(
                coordinator == nil ? MFSmallWindowStateClosed : coordinator.state),
            @"stateValue": @(coordinator == nil ?
                MFSmallWindowStateClosed : coordinator.state),
            @"hasActiveRequest": @(coordinator.activeRequest != nil),
            @"hasActiveSession": @(coordinator.activeSession != nil)
        },
        @"presenter": presenterSummary,
        @"surfaceLease": @{
            @"owner": MFSmallWindowSurfaceOwnerName(lease.owner),
            @"ownerValue": @(lease.owner),
            @"sourceOwnerValue": @(lease.sourceOwner),
            @"targetOwner": MFSmallWindowSurfaceOwnerName(lease.targetOwner),
            @"targetOwnerValue": @(lease.targetOwner),
            @"transferPhase": @(lease.transferPhase),
            @"generation": @(lease.generation),
            @"underlayPolicy": MFSmallWindowUnderlayPolicyName(
                lease.underlayPolicy),
            @"targetUnderlayPolicy": MFSmallWindowUnderlayPolicyName(
                lease.targetUnderlayPolicy)
        },
        @"openTransaction": [openSummary copy],
        @"workspaceHandoff": [handoffSummary copy],
        @"activeReport": [activeReportSummary copy]
    };
}

- (NSDictionary<NSString *, id> *)rootActiveSessionIndexSnapshot {
    if (!self.routerMode) {
        return @{};
    }
    NSArray<MFSmallWindowSessionRecord *> *allRecords =
        self.routingComponent.sessionRegistry.records ?: @[];
    NSUInteger includedStart = allRecords.count > 8 ? allRecords.count - 8 : 0;
    NSArray<MFSmallWindowSessionRecord *> *includedRecords =
        allRecords.count == 0 ? @[] : [allRecords subarrayWithRange:NSMakeRange(
            includedStart, allRecords.count - includedStart)];
    NSArray<MFSmallWindowSessionRecord *> *omittedRecords =
        includedStart == 0 ? @[] : [allRecords subarrayWithRange:
            NSMakeRange(0, includedStart)];
    NSMutableDictionary<NSString *, id> *activeByBundle =
        [NSMutableDictionary dictionaryWithCapacity:includedRecords.count];
    NSMutableArray<NSString *> *includedBundles = [NSMutableArray array];
    NSMutableArray<NSString *> *omittedBundles = [NSMutableArray array];
    for (MFSmallWindowSessionRecord *record in includedRecords) {
        activeByBundle[record.bundleIdentifier] =
            [self compactActiveSessionEntryForRecord:record];
        [includedBundles addObject:record.bundleIdentifier];
    }
    NSUInteger omittedBundleListCount = MIN((NSUInteger)16,
                                             omittedRecords.count);
    for (NSUInteger index = 0; index < omittedBundleListCount; index += 1) {
        MFSmallWindowSessionRecord *record = omittedRecords[index];
        [omittedBundles addObject:record.bundleIdentifier];
    }
    NSDictionary<NSString *, id> *registrySnapshot =
        self.routingComponent.sessionRegistry.diagnosticSnapshot ?: @{};
    return @{
        @"schemaVersion": MFMeiFlowReportSchema,
        @"packageVersion": MFCandidatePackageVersion,
        @"candidateIdentity": MFMeiFlowCandidateIdentity(),
        @"reportKind": @"root-active-session-index",
        @"generatedAt": [NSDate date],
        @"status": self.routingComponent.transitionInFlight ?
            @"router-transition-in-flight" : @"stable",
        @"sizeTargetBytes": @(256 * 1024),
        @"router": @{
            @"transitionInFlight": @(self.routingComponent.transitionInFlight),
            @"transitionBundleIdentifier":
                self.routingComponent.transitionBundleIdentifier ?: @"",
            @"transitionGeneration":
                @(self.routingComponent.transitionGeneration),
            @"transitionRequiresGeneration":
                @(self.routingComponent.transitionRequiresGeneration),
            @"pendingOpenCount": @(self.routingComponent.pendingOpenRequests.count),
            @"pendingCloseCount": @(self.routingComponent.pendingCloseRequests.count),
            @"pendingLauncherIntentPresent": @(
                self.routingComponent.pendingLauncherIntent != nil),
            @"pendingLauncherIntentGeneration":
                self.routingComponent.pendingLauncherIntent[@"intentGeneration"] ?: @0,
            @"pendingLauncherIntentBundleIdentifier":
                self.routingComponent.pendingLauncherIntent[@"bundleIdentifier"] ?: @"",
            @"pendingLauncherIntentSource":
                self.routingComponent.pendingLauncherIntent[@"source"] ?: @0,
            @"pendingLauncherIntentDrainScheduled": @(
                self.routingComponent.pendingLauncherIntentDrainScheduled),
            @"manualClosePolicy": @"immediate-scene-background",
            // B25: per-class live instances of the per-window objects.
            @"liveObjects": MFLiveObjectCounts(),
            // B25: system objects obtained per window that are still alive.
            @"liveSystemObjects": MFLiveSystemObjectCounts(),
            @"liveSystemObjectDetails": MFLiveSystemObjectDetails(),
            @"lockStateRecoveryWitnessArmed": @(
                self.routingComponent.lockStateRecoveryWitnessArmed),
            @"lockStateRecoveryInFlight": @(
                self.routingComponent.lockStateRecoveryInFlight),
            @"lockStateRecoveryVisualFreezeActive": @(
                self.routingComponent.lockStateRecoveryVisualFreezeActive),
            @"lockStateRecoveryVisualFreezeSequence": @(
                self.routingComponent.lockStateRecoveryVisualFreezeSequence),
            @"lockStateRecoveryPendingWitnessCount": @(
                self.routingComponent.pendingLockStateRecoveryWitnesses.count),
            @"pendingLauncherInteractionEventCount":
                @(self.routingComponent.pendingLauncherInteractionEvents.count),
            @"switcherVisualOcclusionActive": @(
                self.routingComponent.switcherVisualOcclusionActive),
            @"visibleSwitcherWindowToken":
                MFSmallWindowObjectToken(self.routingComponent.visibleSwitcherWindow),
            @"visibleSwitcherWindowLevel": @(
                self.routingComponent.visibleSwitcherWindow == nil ? -1.0 :
                self.routingComponent.visibleSwitcherWindow.windowLevel),
            @"pendingInteractiveReplacementBundleIdentifier":
                self.routingComponent.pendingInteractiveReplacementBundleIdentifier ?: @"",
            @"fullscreenTargetBundleIdentifier":
                self.routingComponent.fullscreenTargetBundleIdentifier ?: @""
        },
        @"registry": @{
            @"maximumFloatingSessionCount":
                registrySnapshot[@"maximumFloatingSessionCount"] ?: @0,
            @"recordCount": registrySnapshot[@"recordCount"] ?: @0,
            @"floatingRecordCount":
                registrySnapshot[@"floatingRecordCount"] ?: @0,
            @"focusedBundleIdentifier":
                registrySnapshot[@"focusedBundleIdentifier"] ?: @"",
            @"invariantsValid": registrySnapshot[@"invariantsValid"] ?: @NO
        },
        @"scenePresenterOwnerObserver":
            [[MFSceneOwnerHandoffController sharedController]
                diagnosticSnapshot],
        @"keyboardCarrier":
            [[MFKeyboardCarrierController sharedController]
                diagnosticSnapshot],
        @"globalLauncher":
            [self.routingComponent.launcherController diagnosticSnapshot],
        @"entryLimit": @8,
        @"includedEntryCount": @(includedBundles.count),
        @"omittedEntryCount": @(omittedRecords.count),
        @"listedOmittedEntryCount": @(omittedBundles.count),
        @"omittedBundleIdentifierListTruncated":
            @(omittedRecords.count > omittedBundles.count),
        @"includedBundleIdentifiers": [includedBundles copy],
        @"omittedBundleIdentifiers": [omittedBundles copy],
        @"activeReportsByBundle": [activeByBundle copy]
    };
}

- (void)reconcileKeyboardExternalizationStateForReason:(NSString *)reason {
    if (!self.routerMode || ![NSThread isMainThread]) {
        return;
    }
    MFSmallWindowSessionRecord *record = self.routingComponent.sessionRegistry.interactiveRecord;
    MFSmallWindowService *worker =
        [self.routingComponent serviceFacadeForBundleIdentifier:record.bundleIdentifier ?: @""];
    MFSmallWindowSessionContext *context = worker.context;
    MFSmallWindowCoordinator *coordinator = context.coordinator;
    MFSmallWindowShellPresenter *presenter = context.presenter;
    id<MFHostedSceneSession> session = coordinator.activeSession;
    NSString *sceneIdentifier =
        [session respondsToSelector:@selector(sceneIdentifierValue)]
            ? session.sceneIdentifierValue : @"";
    BOOL stableFloatingOwner = context != nil &&
        MFSmallWindowSurfaceLeaseIsValid([context surfaceLeasePointer]) &&
        context.surfaceLease.owner ==
            MFSmallWindowSurfaceOwnerMeiFlowFloating &&
        context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseIdle;
    BOOL externalizationEnabled = MFSmallWindowPreferenceBool(
        @"KeyboardExternalizationEnabled", NO);
    BOOL active = externalizationEnabled &&
        !self.routingComponent.transitionInFlight && record != nil &&
        worker != nil && context != nil && coordinator != nil &&
        presenter != nil && session != nil &&
        record.presentation ==
            MFSmallWindowSessionPresentationLightweight &&
        !record.isTransitionInFlight && !context.isTransitionInFlight &&
        record.sessionContext == context && record.coordinator == coordinator &&
        record.presenter == presenter &&
        coordinator.state == MFSmallWindowStateLightweight &&
        presenter.presentationMode ==
            MFSmallWindowShellPresentationModeLightweight &&
        coordinator.activeSession == session &&
        session.phase == MFHostedSceneSessionPhaseReady &&
        sceneIdentifier.length > 0 && stableFloatingOwner;
    NSString *bundleIdentifier = active ? record.bundleIdentifier : @"";
    if (!active) {
        sceneIdentifier = @"";
    }
    NSString *fingerprint = [NSString stringWithFormat:@"%d|%@|%@",
        active,
        bundleIdentifier ?: @"",
        sceneIdentifier ?: @""];
    if ([self.routingComponent.keyboardExternalizationFingerprint isEqualToString:fingerprint]) {
        return;
    }
    self.routingComponent.keyboardExternalizationFingerprint = fingerprint;
    self.routingComponent.keyboardExternalizationGeneration += 1;
    [MFKeyboardStateBridge publishExternalizationState:@{
        @"bundleIdentifier": bundleIdentifier ?: @"",
        @"sceneIdentifier": sceneIdentifier ?: @"",
        @"active": @(active),
        @"generation": @(self.routingComponent.keyboardExternalizationGeneration),
        @"publishedAt": [NSDate date]
    }];
    NSLog(@"[MeiFlow] small-window keyboard-externalization stage=reconciled enabled=%d active=%d bundle=%@ scene=%@ generation=%llu reason=%@",
          externalizationEnabled,
          active,
          bundleIdentifier ?: @"",
          sceneIdentifier ?: @"",
          self.routingComponent.keyboardExternalizationGeneration,
          reason ?: @"");
}

- (void)persistRootActiveSessionIndex {
    [MFBarrageEventBridge refreshFullscreenEligibility];
    [self reconcileCameraAccessScope];
    if (!self.routerMode) {
        [self.router persistRootActiveSessionIndex];
        return;
    }
    // Floating roles just changed: a deferred landscape reset may now run.
    [[MFLandscapeHorizontalResetRequest sharedRequest] runPendingIfIdle];
    // Explicit stable/terminal state writes supersede any pending diagnostic
    // coalescing window. The delayed block observes the new generation and
    // cannot overwrite this newer state.
    self.routingComponent.rootActiveSessionIndexPersistGeneration += 1;
    self.routingComponent.rootActiveSessionIndexPersistScheduled = NO;
    [self reconcileKeyboardExternalizationStateForReason:
        @"active-session-index-persist"];
    NSDictionary<NSString *, id> *snapshot =
        [self rootActiveSessionIndexSnapshot];
    if (snapshot.count > 0) {
        [self.routingComponent.reportStore enqueueReport:snapshot terminal:NO];
    }
}

- (void)beginReportForBundleIdentifier:(NSString *)bundleIdentifier
                                source:(MFSmallWindowRequestSource)source {
    self.context.operationRequestIdentifier = MFSmallWindowOperationRequestIdentifier(
        MFSmallWindowOptionalRequestIdentifier(self.context.operationRequestIdentifier) ?:
            self.context.notificationRequestIdentifier);
    self.context.activeReportEvents = [NSMutableArray array];
    self.context.activeReportTerminal = NO;
    self.context.activeReport = [@{
        @"schemaVersion": MFMeiFlowReportSchema,
        @"packageVersion": MFCandidatePackageVersion,
        @"candidateIdentity": MFMeiFlowCandidateIdentity(),
        @"businessLogicBaseline": @"bundle-context-three-independent-roles-current-workspace-close",
        @"requestIdentifier": self.context.operationRequestIdentifier,
        @"source": MFSmallWindowRequestSourceName(source),
        @"targetBundleIdentifier": bundleIdentifier,
        @"startedAt": [NSDate date],
        @"status": @"opening",
        @"containsNotificationContent": @NO,
        @"diagnosticOnlyBuild": @NO,
        @"surfaceTimelineIntervalSeconds": @0.05,
        @"surfaceTimelineDurationSeconds": @6.0,
        @"surfaceTimelineStopsAtOpenCommit": @YES,
        @"globalLauncher": [self.routingComponent.launcherController diagnosticSnapshot],
        @"scenePresenterOwnerObserver":
            [[MFSceneOwnerHandoffController sharedController]
                diagnosticSnapshot],
        @"taskBridge": [[MFSceneTaskLifecycleBridge sharedBridge]
            diagnosticSnapshot],
        @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
            [self.context surfaceLeasePointer],
            self.context.surfaceLeaseBundleIdentifier
        ),
        @"openTransaction": [self.context.openTransaction
            diagnosticSnapshotAtDate:[NSDate date]],
        @"reportStore": @{
            @"currentReportPath": self.routingComponent.reportStore.currentReportPath ?: @"",
            @"historyReportPath": self.routingComponent.reportStore.historyReportPath ?: @"",
            @"maximumCurrentBytes": @(self.routingComponent.reportStore.maximumCurrentBytes),
            @"maximumHistoryBytes": @(self.routingComponent.reportStore.maximumHistoryBytes),
            @"maximumHistoryEntries": @(self.routingComponent.reportStore.maximumHistoryEntries),
            @"writesAreAsynchronous": @YES
        }
    } mutableCopy];
    self.context.surfaceTimelineSamples = [NSMutableArray array];
    // Launcher events are produced by the global root controller. The newly
    // admitted worker atomically drains that queue and binds only the gesture
    // whose explicit selection/commit tag matches this immutable bundle.
    NSMutableArray<NSDictionary<NSString *, id> *> *launcherQueue =
        self.router != nil ? self.router.routingComponent.pendingLauncherInteractionEvents :
                             self.routingComponent.pendingLauncherInteractionEvents;
    NSArray<NSDictionary<NSString *, id> *> *pendingLauncherEvents =
        [launcherQueue copy];
    [launcherQueue removeAllObjects];
    for (NSDictionary<NSString *, id> *entry in pendingLauncherEvents) {
        NSString *event = [entry[@"event"] isKindOfClass:NSString.class]
            ? entry[@"event"] : @"";
        NSMutableDictionary<NSString *, id> *details =
            [([entry[@"details"] isKindOfClass:NSDictionary.class]
                ? entry[@"details"] : @{}) mutableCopy];
        NSString *taggedBundle =
            [details[@"bundleIdentifier"] isKindOfClass:NSString.class] ?
                details[@"bundleIdentifier"] :
            ([details[@"selectedIdentifier"] isKindOfClass:NSString.class] ?
                details[@"selectedIdentifier"] : @"");
        if (taggedBundle.length > 0 &&
            ![taggedBundle isEqualToString:bundleIdentifier]) {
            continue;
        }
        if (entry[@"capturedAt"] != nil) {
            details[@"capturedAt"] = entry[@"capturedAt"];
        }
        [self recordReportEvent:event details:[details copy] terminal:NO];
    }
    [self recordReportEvent:@"request-received" details:nil terminal:NO];
}

- (void)recordReportEventDirect:(NSString *)event
                  details:(NSDictionary<NSString *, id> *)details
                 terminal:(BOOL)terminal {
    if (self.context.activeReport == nil || self.context.activeReportTerminal ||
        event.length == 0) {
        return;
    }
    if ([event hasPrefix:@"fullscreen-"] || [event isEqual:@"workspace-full-surface-owner-committed"] ||
        [event isEqual:@"open-owner-classified"] || [event isEqual:@"initial-host-geometry-reconciled"]) {
        NSMutableDictionary *evidence=[MFPresentationContinuityEvidence(self.context.presenter) mutableCopy];
        id<MFHostedSceneSession> observedSession=self.context.coordinator.activeSession;
        NSDictionary *sessionFacts=observedSession.diagnosticSnapshot ?: @{};
        evidence[@"session"]=@{@"bundle":self.context.bundleIdentifier ?: @"",
            @"token":MFSmallWindowObjectToken(observedSession),
            @"scene":sessionFacts[@"sceneIdentifier"] ?: @"",
            @"sceneToken":sessionFacts[@"sceneToken"] ?: @"",
            @"processToken":sessionFacts[@"clientProcessToken"] ?: @"",
            @"readiness":sessionFacts[@"presentationReadiness"] ?: @{},
            @"readinessScope":@"hosted-session-not-target-first-frame"};
        NSDictionary *handoff=[details[@"handoff"] isKindOfClass:NSDictionary.class] ? details[@"handoff"] : @{};
        evidence[@"operation"]=@{@"requestIdentifier":self.context.activeReport[@"requestIdentifier"] ?: @"",
            @"bundle":self.context.bundleIdentifier ?: @"",@"event":event,
            @"handoffIdentifier":handoff[@"handoffIdentifier"] ?: @"",
            @"handoffGeneration":handoff[@"generation"] ?: @0,
            @"handoffPhase":handoff[@"phase"] ?: @"",
            @"targetFirstFrameProven":@NO};
        NSMutableDictionary *expanded=[details mutableCopy] ?: [NSMutableDictionary new];
        expanded[@"presentationContinuity"]=evidence;
        expanded[@"readinessEvidenceScope"]=@"hosted-session-structural-not-target-first-frame";
        details=expanded;
        MFLogPresentationContinuity(event,evidence);
    }
    NSMutableDictionary<NSString *, id> *entry = [@{
        @"event": event,
        @"date": [NSDate date],
        @"state": MFSmallWindowStateName(self.context.coordinator == nil
            ? MFSmallWindowStateClosed
            : self.context.coordinator.state)
    } mutableCopy];
    if (details.count > 0) {
        entry[@"details"] = details;
    }
    if (self.context.activeReportEvents.count >= 180) {
        [self.context.activeReportEvents removeObjectAtIndex:0];
    }
    [self.context.activeReportEvents addObject:[entry copy]];
    self.context.activeReport[@"status"] = event;
    BOOL activePresentationRemains = self.context.coordinator != nil &&
        self.context.coordinator.state != MFSmallWindowStateClosed;
    if (terminal && !activePresentationRemains &&
        self.context.openTransaction.isInFlight) {
        BOOL closeCancelledOpen = [event isEqualToString:@"closed"] ||
            [event isEqualToString:@"closed-keepalive"];
        if (closeCancelledOpen) {
            [self.context.openTransaction markCancelledWithReason:event
                                                   atDate:[NSDate date]];
        } else {
            [self.context.openTransaction markFailedWithReason:event
                                                atDate:[NSDate date]];
        }
    }
    BOOL resetsTerminalTransaction = terminal &&
        !activePresentationRemains && self.context.openTransaction.isTerminal;
    if (terminal) {
        self.context.activeReport[@"finishedAt"] = [NSDate date];
        self.context.activeReport[@"success"] = @(
            [event isEqualToString:@"closed"] ||
            [event isEqualToString:@"closed-keepalive"] ||
            [event isEqualToString:@"fullscreen-handoff-completed"]
        );
        self.context.activeReport[@"launcherUnlockAfterTerminal"] =
            @(!activePresentationRemains);
        self.context.activeReport[@"openTransactionResetAfterTerminalReport"] =
            @(resetsTerminalTransaction);
    }
    [self persistActiveReportTerminal:terminal];
    if (terminal) {
        // Terminal cleanup is already owned here. Suppress the old rollback
        // callback before cancelling its optional, not-yet-issued restoration.
        self.context.pendingWorkspaceRestorationCancellation = nil;
        [self.context cancelPendingWorkspaceRestorationWithReason:
            @"request-terminal"];
        // Seal the request immediately after enqueueing its terminal snapshot.
        // Late Home/Workspace callbacks belong to the old generation and must
        // never overwrite the persisted terminal status.
        self.context.activeReportTerminal = YES;
        self.context.activeReport = nil;
        self.context.activeReportEvents = nil;
        [self.context.surfaceTimelineSamples removeAllObjects];
        if (!activePresentationRemains) {
            [self.routingComponent.launcherController setHiddenForActiveWindow:NO];
            if (resetsTerminalTransaction) {
                [self.context.openTransaction resetToIdle];
            }
        }
        [self.router worker:self didReachTerminalEvent:event];
    }
}

- (void)sampleSurfaceTimelineForCoordinator:
        (MFSmallWindowCoordinator *)coordinator
                           presenter:(MFSmallWindowShellPresenter *)presenter
                    bundleIdentifier:(NSString *)bundleIdentifier
                          generation:(NSUInteger)generation
                         sampleIndex:(NSUInteger)sampleIndex {
    if (self.context.coordinator != coordinator ||
        self.context.presenter != presenter ||
        self.context.surfaceTimelineGeneration != generation ||
        coordinator.activeSession == nil) {
        return;
    }
    BOOL openCommitted = self.context.openTransaction.state ==
        MFSmallWindowOpenTransactionStateCommitted;
    NSDictionary<NSString *, id> *session =
        coordinator.activeSession.diagnosticSnapshot;
    NSDictionary<NSString *, id> *readiness =
        [session[@"presentationReadiness"]
            isKindOfClass:NSDictionary.class] ?
            session[@"presentationReadiness"] : @{};
    NSDate *startedAt = [self.context.activeReport[@"startedAt"]
        isKindOfClass:NSDate.class] ? self.context.activeReport[@"startedAt"] : nil;
    NSDictionary<NSString *, id> *surfaceBinding =
        [presenter surfaceBindingSnapshotForSession:
            coordinator.activeSession];
    [self.context.surfaceTimelineSamples addObject:@{
        @"capturedAt": [NSDate date],
        @"offsetSeconds": startedAt == nil ? @0 :
            @(-[startedAt timeIntervalSinceNow]),
        @"sampleIndex": @(sampleIndex),
        @"bundleIdentifier": bundleIdentifier ?: @"",
        @"coordinatorState": MFSmallWindowStateName(coordinator.state),
        @"hostRevealed": @(self.context.activeHostRevealed),
        @"openTransactionState": MFSmallWindowOpenTransactionStateName(
            self.context.openTransaction.state),
        @"sceneToken": session[@"sceneToken"] ?: @"",
        @"handleToken": session[@"handleToken"] ?: @"",
        @"hostClass": session[@"hostClass"] ?: @"",
        @"hostWindowAttached": session[@"hostWindowAttached"] ?: @NO,
        @"presentationReadiness": readiness,
        @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
        @"shell": MFCompactShellDiagnostics(
            [presenter diagnosticSnapshot]
        ),
        @"startupPlaceholder":
            @{@"available":@NO,@"policy":@"native-surface-only"}
    }];
    if (openCommitted) {
        // Preserve one final committed sample, then stop the production
        // bounded diagnostic timeline. Stable owners are covered by lifecycle
        // events and explicit root-index writes; continuing after commit only
        // repeats private Scene/Surface/Shell traversal on SpringBoard main.
        [self persistActiveReport];
        return;
    }
    if (sampleIndex == 0 || sampleIndex % 8 == 0) {
        [self persistActiveReport];
    }
    if (sampleIndex + 1 >= 24) {
        [self persistActiveReport];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(0.25 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self sampleSurfaceTimelineForCoordinator:coordinator
                                         presenter:presenter
                                  bundleIdentifier:bundleIdentifier
                                        generation:generation
                                       sampleIndex:sampleIndex + 1];
    });
}

// Remove obsolete report keys from older releases; normal preferences are
// intentionally left untouched (called once from the composition root).
- (void)clearLegacyReportKeys {
// Remove obsolete report keys from older releases; normal preferences are
// intentionally left untouched.
CFPreferencesSetAppValue(
    MFSmallWindowProductionReportKey,
    NULL,
    MFSmallWindowPreferencesDomain
);
CFPreferencesSetAppValue(
    MFSmallWindowProductionReportHistoryKey,
    NULL,
    MFSmallWindowPreferencesDomain
);
BOOL legacyReportKeysRemoved =
    CFPreferencesAppSynchronize(MFSmallWindowPreferencesDomain);
NSLog(@"[MeiFlow] small-window report-store stage=legacy-keys-cleared synchronized=%@",
      legacyReportKeysRemoved ? @"yes" : @"no");
}

// A launcher interaction goes into the focused window's report, or waits in
// the root's bounded queue (handed over by the composition root).
- (void)recordLauncherInteractionEvent:(NSString *)event details:(NSDictionary<NSString *, id> *)details {
    if (event.length == 0) {
        return;
    }
    MFSmallWindowSessionRecord *focused = self.routingComponent.sessionRegistry.focusedRecord;
    MFSmallWindowService *worker =
        [self.routingComponent serviceFacadeForBundleIdentifier:focused.bundleIdentifier ?: @""];
    if (worker.context.activeReport != nil &&
        worker.context.coordinator != nil &&
        ((MFSmallWindowCoordinator *)worker.context.coordinator).state !=
            MFSmallWindowStateClosed) {
        [worker recordReportEvent:event details:details terminal:NO];
        return;
    }
    if (self.routingComponent.pendingLauncherInteractionEvents.count >= 24) {
        [self.routingComponent.pendingLauncherInteractionEvents removeObjectAtIndex:0];
    }
    [self.routingComponent.pendingLauncherInteractionEvents addObject:@{
        @"event": event,
        @"details": details ?: @{},
        @"capturedAt": [NSDate date]
    }];
    [self persistRootActiveSessionIndex];
}
