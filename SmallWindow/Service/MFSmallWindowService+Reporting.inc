- (void)requestRootActiveSessionIndexPersist {
    [MFBarrageEventBridge refreshFullscreenEligibility];
    [self reconcileCameraAccessScope];
    MFSmallWindowService *root = self.rootService;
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
    if (!self.isRootService) {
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
        @"status": self.admissionController.transitionInFlight ?
            @"router-transition-in-flight" : @"stable",
        @"sizeTargetBytes": @(256 * 1024),
        @"router": @{
            @"transitionInFlight": @(self.admissionController.transitionInFlight),
            @"transitionBundleIdentifier":
                self.admissionController.transitionBundleIdentifier ?: @"",
            @"transitionGeneration":
                @(self.admissionController.transitionGeneration),
            @"transitionRequiresGeneration":
                @(self.admissionController.transitionRequiresGeneration),
            @"pendingOpenCount": @(self.admissionController.pendingOpenRequests.count),
            @"pendingCloseCount": @(self.admissionController.pendingCloseRequests.count),
            @"pendingLauncherIntentPresent": @(
                self.admissionController.pendingLauncherIntent != nil),
            @"pendingLauncherIntentGeneration":
                self.admissionController.pendingLauncherIntent[@"intentGeneration"] ?: @0,
            @"pendingLauncherIntentBundleIdentifier":
                self.admissionController.pendingLauncherIntent[@"bundleIdentifier"] ?: @"",
            @"pendingLauncherIntentSource":
                self.admissionController.pendingLauncherIntent[@"source"] ?: @0,
            @"pendingLauncherIntentDrainScheduled": @(
                self.admissionController.pendingLauncherIntentDrainScheduled),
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
                self.admissionController.pendingInteractiveReplacementBundleIdentifier ?: @"",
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
    if (!self.isRootService || ![NSThread isMainThread]) {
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
        !self.admissionController.transitionInFlight && record != nil &&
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

- (void)clearLegacyReportKeys {
// Remove obsolete report keys from older releases; normal preferences are
// intentionally left untouched.
MFPreferencesSetValue((__bridge NSString *)MFSmallWindowProductionReportKey, nil);
MFPreferencesSetValue((__bridge NSString *)MFSmallWindowProductionReportHistoryKey, nil);
BOOL legacyReportKeysRemoved = MFPreferencesSynchronizeDomain(nil);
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
