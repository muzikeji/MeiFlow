// The worker half of the reporting slice (audit D1, second step): one bundle
// session's own report (begin, events, surface timeline, persist); the root
// half (the active-session index, keyboard externalization, launcher events)
// lives in MFSmallWindowReportingController (the Router owns it, 2026-10-27).
// Report events cross the typed Worker execution boundary; the direct path
// is the fallback while the execution object is not bound yet.
- (void)recordReportEvent:(NSString *)event
                  details:(NSDictionary<NSString *, id> *)details
                 terminal:(BOOL)terminal {
    MFSmallWindowWorker *worker = self.workerComponent;
    if (worker != nil && worker.execution != nil) {
        [worker.execution recordReportEvent:event
                                    details:details
                                   terminal:terminal];
        return;
    }
    [self recordReportEventDirect:event details:details terminal:terminal];
}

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
        self.router != nil ? self.router.admissionController.pendingLauncherInteractionEvents :
                             self.admissionController.pendingLauncherInteractionEvents;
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

// A worker asks the root to persist the index (the root half of this slice).
- (void)persistRootActiveSessionIndex {
    [MFBarrageEventBridge refreshFullscreenEligibility];
    [self reconcileCameraAccessScope];
    [self.router persistRootActiveSessionIndex];
}
