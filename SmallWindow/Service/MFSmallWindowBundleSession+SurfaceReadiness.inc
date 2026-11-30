- (void)scheduleSurfaceReadinessForCoordinator:
        (MFSmallWindowCoordinator *)coordinator
                               bundleIdentifier:(NSString *)bundleIdentifier
                                     generation:(NSUInteger)generation
                                          delay:(NSTimeInterval)delay {
    if (self.context.coordinator != coordinator ||
        self.context.surfaceReadinessGeneration != generation ||
        coordinator.activeSession == nil) {
        return;
    }
    self.context.surfaceReadinessScheduleGeneration += 1;
    NSUInteger scheduleGeneration =
        self.context.surfaceReadinessScheduleGeneration;
    NSTimeInterval boundedDelay = isfinite(delay) ?
        MIN(MAX(delay, 0.0), 0.5) : 0.5;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(boundedDelay * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (self.context.coordinator != coordinator ||
            self.context.surfaceReadinessGeneration != generation ||
            self.context.surfaceReadinessScheduleGeneration !=
                scheduleGeneration ||
            coordinator.activeSession == nil) {
            return;
        }
        NSUInteger pollIndex = self.context.surfaceReadinessPollIndex;
        self.context.surfaceReadinessPollIndex += 1;
        [self waitForSurfaceForCoordinator:coordinator
                          bundleIdentifier:bundleIdentifier
                                generation:generation
                                 pollIndex:pollIndex];
    });
}

- (void)waitForSurfaceForCoordinator:(MFSmallWindowCoordinator *)coordinator
                    bundleIdentifier:(NSString *)bundleIdentifier
                          generation:(NSUInteger)generation
                           pollIndex:(NSUInteger)pollIndex {
    if (self.context.coordinator != coordinator ||
        self.context.surfaceReadinessGeneration != generation ||
        coordinator.activeSession == nil) {
        return;
    }
    if (self.context.interactiveShrink.sourceCaptured &&
        !self.context.bootstrapUnderlayRestoreIssued &&
        (MFOpenTimelineMark(@"live-preview"), [self.context.presenter beginInteractiveShrinkPreviewForSession:coordinator.activeSession])) {
        self.context.stagedHostGeometryReconciled = YES;
        [self beginBootstrapUnderlayRestorationForBundleIdentifier:bundleIdentifier
            fromSource:coordinator.activeRequest.source];
    }
    NSDictionary<NSString *, id> *snapshot =
        coordinator.activeSession.diagnosticSnapshot;
    NSDictionary<NSString *, id> *readiness =
        [snapshot[@"presentationReadiness"]
            isKindOfClass:NSDictionary.class]
                ? snapshot[@"presentationReadiness"] : @{};
    NSDictionary<NSString *, id> *runtimeContracts =
        [snapshot[@"runtimeContracts"] isKindOfClass:NSDictionary.class]
            ? snapshot[@"runtimeContracts"] : @{};
    NSDictionary<NSString *, id> *hostDetails =
        [snapshot[@"hostDetails"] isKindOfClass:NSDictionary.class] ?
            snapshot[@"hostDetails"] : @{};
    BOOL directNativeSceneViewHost =
        [hostDetails[@"directNativeSceneViewHost"] boolValue] &&
        [hostDetails[@"nativeSceneViewHandleIdentityVerified"] boolValue];
    NSDictionary<NSString *, id> *orientationPolicy =
        [runtimeContracts[@"targetOrientationPolicy"]
            isKindOfClass:NSDictionary.class]
                ? runtimeContracts[@"targetOrientationPolicy"] : @{};
    MFSmallWindowOrientationAspect requiredAspect =
        (MFSmallWindowOrientationAspect)[
            orientationPolicy[@"aspectValue"] integerValue];
    BOOL orientationConstrained =
        [orientationPolicy[@"constrained"] boolValue] &&
        (requiredAspect == MFSmallWindowOrientationAspectPortrait ||
         requiredAspect == MFSmallWindowOrientationAspectLandscape);
    CGSize nativeHostSize = coordinator.activeSession.hostView.bounds.size;
    BOOL hostAspectMatches = !orientationConstrained ||
        MFSmallWindowOrientationAspectMatchesSize(
            requiredAspect,
            (MFSmallWindowOrientationSize){
                nativeHostSize.width, nativeHostSize.height});
    NSDictionary<NSString *, id> *clientGeometryWitness =
        orientationConstrained ? MFSmallWindowClientGeometryWitness(
            coordinator.activeSession, bundleIdentifier, requiredAspect) :
            @{ @"ready": @YES, @"reason": @"orientation-unconstrained" };
    BOOL directHostClientLifecycleReady = directNativeSceneViewHost &&
        [clientGeometryWitness[@"active"] boolValue] &&
        [clientGeometryWitness[@"exactIdentity"] boolValue] &&
        [clientGeometryWitness[@"fresh"] boolValue] &&
        [clientGeometryWitness[@"orientationMatches"] boolValue];
    BOOL clientWindowGeometryReady = directNativeSceneViewHost ?
        directHostClientLifecycleReady :
        [clientGeometryWitness[@"ready"] boolValue];
    BOOL clientWindowAspectMatches =
        [clientGeometryWitness[@"windowGeometryReady"] boolValue];
    if (directNativeSceneViewHost &&
        (pollIndex == 0 || directHostClientLifecycleReady)) {
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=direct-host-client-witness-v143 bundle=%@ poll=%lu ready=%d active=%d exact=%d fresh=%d orientation=%ld orientationMatch=%d bounds=%@x%@ boundsMatch=%d boundsRequired=0 geometryAuthority=native-scene-view-reference-size businessMutation=0",
              bundleIdentifier ?: @"",
              (unsigned long)pollIndex,
              directHostClientLifecycleReady,
              [clientGeometryWitness[@"active"] boolValue],
              [clientGeometryWitness[@"exactIdentity"] boolValue],
              [clientGeometryWitness[@"fresh"] boolValue],
              (long)[clientGeometryWitness[@"interfaceOrientation"]
                  integerValue],
              [clientGeometryWitness[@"orientationMatches"] boolValue],
              clientGeometryWitness[@"width"] ?: @0,
              clientGeometryWitness[@"height"] ?: @0,
              [clientGeometryWitness[@"boundsMatches"] boolValue]);
    }
    NSString *currentLayerSignature =
        MFSmallWindowNativeLayerSignature(snapshot);
    BOOL replacementLayerObserved =
        self.context.nativeOrientationPresenterRefreshSucceeded &&
        self.context.nativeOrientationInitialLayerSignature.length > 0 &&
        currentLayerSignature.length > 0 &&
        ![currentLayerSignature isEqualToString:
            self.context.nativeOrientationInitialLayerSignature];
    if (replacementLayerObserved) {
        self.context.nativeOrientationReplacementLayerSignature =
            currentLayerSignature;
    }
    if (orientationConstrained && !hostAspectMatches &&
        clientWindowGeometryReady && currentLayerSignature.length > 0 &&
        !self.context.nativeOrientationPresenterRefreshAttempted &&
        !self.context.nativeOrientationPresenterRefreshInFlight) {
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=opening-refresh-trigger-v120 bundle=%@ poll=%lu requiredAspect=%ld clientReady=%d clientWindowReady=%d clientActive=%d clientExact=%d clientFresh=%d clientOrientation=%ld clientOrientationMatch=%d clientBounds=%@x%@ clientBoundsMatch=%d geometryGeneration=%@ nativeHost=%.3fx%.3f hostAspectMatch=%d initialLayer=%@ businessMutation=0",
              bundleIdentifier ?: @"",
              (unsigned long)pollIndex,
              (long)requiredAspect,
              clientWindowGeometryReady,
              clientWindowAspectMatches,
              [clientGeometryWitness[@"active"] boolValue],
              [clientGeometryWitness[@"exactIdentity"] boolValue],
              [clientGeometryWitness[@"fresh"] boolValue],
              (long)[clientGeometryWitness[@"interfaceOrientation"] integerValue],
              [clientGeometryWitness[@"orientationMatches"] boolValue],
              clientGeometryWitness[@"width"] ?: @0,
              clientGeometryWitness[@"height"] ?: @0,
              [clientGeometryWitness[@"boundsMatches"] boolValue],
              clientGeometryWitness[@"geometryGeneration"] ?: @0,
              nativeHostSize.width,
              nativeHostSize.height,
              hostAspectMatches,
              currentLayerSignature);
        self.context.nativeOrientationPresenterRefreshAttempted = YES;
        self.context.nativeOrientationPresenterRefreshInFlight = YES;
        self.context.nativeOrientationInitialLayerSignature =
            currentLayerSignature;
        [self recordReportEvent:
            @"native-orientation-presenter-refresh-started"
                        details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"pollIndex": @(pollIndex),
            @"nativeHostSize": NSStringFromCGSize(nativeHostSize),
            @"initialLayerSignature": currentLayerSignature,
            @"clientGeometryWitness": clientGeometryWitness,
            @"sameSceneOnly": @YES,
            @"maximumAttempts": @1,
            @"clientSurfaceRotationApplied": @NO
        }
                       terminal:NO];
        __weak typeof(self) weakSelf = self;
        [coordinator refreshOpeningNativeOrientationSurfaceWithCompletion:
            ^(NSError *refreshError) {
            __strong typeof(weakSelf) self = weakSelf;
            if (self == nil || self.context.coordinator != coordinator ||
                self.context.surfaceReadinessGeneration != generation) {
                return;
            }
            self.context.nativeOrientationPresenterRefreshInFlight = NO;
            self.context.nativeOrientationPresenterRefreshSucceeded =
                refreshError == nil;
            NSDictionary<NSString *, id> *replacementSnapshot =
                coordinator.activeSession.diagnosticSnapshot ?: @{};
            NSString *replacementSignature =
                MFSmallWindowNativeLayerSignature(replacementSnapshot);
            self.context.nativeOrientationReplacementLayerSignature =
                replacementSignature;
            CGSize replacementHostSize =
                coordinator.activeSession.hostView.bounds.size;
            MFVerboseLog(@"[MeiFlow] small-window evidence stage=opening-refresh-completion-v120 bundle=%@ success=%d error=%@ initialLayer=%@ replacementLayer=%@ replacementHost=%.3fx%.3f sameSceneIdentityVerified=%d systemBackgroundMutation=0 businessMutation=0",
                  bundleIdentifier ?: @"",
                  refreshError == nil,
                  refreshError.localizedDescription ?: @"",
                  self.context.nativeOrientationInitialLayerSignature ?: @"",
                  replacementSignature ?: @"",
                  replacementHostSize.width,
                  replacementHostSize.height,
                  refreshError == nil);
            [self recordReportEvent:
                (refreshError == nil ?
                    @"native-orientation-presenter-refresh-completed" :
                    @"native-orientation-presenter-refresh-failed")
                            details:@{
                @"bundleIdentifier": bundleIdentifier,
                @"error": refreshError.localizedDescription ?: @"",
                @"initialLayerSignature":
                    self.context.nativeOrientationInitialLayerSignature ?: @"",
                @"replacementLayerSignature": replacementSignature,
                @"sameSceneIdentityVerifiedByCoordinator": @(
                    refreshError == nil),
                @"systemBackgroundMutation": @NO
            }
                           terminal:NO];
            if (refreshError != nil) {
                [self abortFloatingOpenForCoordinator:coordinator
                                     bundleIdentifier:bundleIdentifier
                                                reason:
                    @"native-orientation-opening-presenter-refresh-failed"
                                               details:@{
                    @"error": refreshError.localizedDescription ?: @"",
                    @"clientGeometryWitness": clientGeometryWitness
                }
                                     restoreFullscreen:
                    self.context.activeRequestStartedFromTargetFullscreen];
                return;
            }
            [self scheduleSurfaceReadinessForCoordinator:coordinator
                                        bundleIdentifier:bundleIdentifier
                                              generation:generation
                                                   delay:0.05];
        }];
        return;
    }
    NSDictionary<NSString *, id> *geometryReconciliation = @{
        @"reconciled": @(self.context.activeHostRevealed),
        @"reason": self.context.activeHostRevealed
            ? @"host-already-revealed" : @"awaiting-native-surface-reconciliation"
    };
    BOOL stagedGeometryReady = self.context.activeHostRevealed ||
        self.context.stagedHostGeometryReconciled;
    if (!self.context.activeHostRevealed) {
        if (self.context.presenter.presentationMode ==
                MFSmallWindowShellPresentationModeStaged &&
            !self.context.stagedHostGeometryReconciled) {
            NSError *geometryError = nil;
            NSDictionary<NSString *, id> *attempt = nil;
            stagedGeometryReady = [self.context.presenter
                reconcileStagedHostGeometryForRequest:
                    coordinator.activeRequest
                                         diagnostics:&attempt
                                               error:&geometryError];
            geometryReconciliation = attempt ?: @{};
            if (!stagedGeometryReady) {
                [self abortFloatingOpenForCoordinator:coordinator
                                     bundleIdentifier:bundleIdentifier
                                                reason:
                    @"staged-host-geometry-reconciliation-failed"
                                               details:@{
                    @"error": geometryError.localizedDescription ?: @"",
                    @"geometry": geometryReconciliation,
                    @"orientationPolicy": orientationPolicy,
                    @"nativeHostSize": NSStringFromCGSize(nativeHostSize)
                }
                                     restoreFullscreen:
                    self.context.activeRequestStartedFromTargetFullscreen];
                return;
            }
            self.context.stagedHostGeometryReconciled = YES;
        } else if (self.context.presenter.presentationMode ==
                MFSmallWindowShellPresentationModeStaged) {
            stagedGeometryReady = YES;
            geometryReconciliation = @{
                @"reconciled": @YES,
                @"changed": @NO,
                @"reason": @"staged-host-geometry-already-reconciled"
            };
        } else {
            // Initial-Mini is staged from the same verified host bounds before
            // this wait begins; changing its role here would alter the launch
            // contract. The aspect gate below still remains mandatory.
            stagedGeometryReady = YES;
            geometryReconciliation = @{
                @"reconciled": @YES,
                @"changed": @NO,
                @"reason": @"initial-non-lightweight-role-used-attached-geometry",
                @"presentationMode": @(
                    self.context.presenter.presentationMode),
                @"clientSurfaceRotationApplied": @NO
            };
        }
    }
    replacementLayerObserved =
        self.context.nativeOrientationPresenterRefreshSucceeded &&
        self.context.nativeOrientationInitialLayerSignature.length > 0 &&
        currentLayerSignature.length > 0 &&
        ![currentLayerSignature isEqualToString:
            self.context.nativeOrientationInitialLayerSignature];
    NSDictionary<NSString *, id> *shellSnapshot =
        [self.context.presenter diagnosticSnapshot];
    NSDictionary<NSString *, id> *displayCoordinateMapping =
        [shellSnapshot[@"displayCoordinateMapping"]
            isKindOfClass:NSDictionary.class] ?
            shellSnapshot[@"displayCoordinateMapping"] : @{};
    BOOL displayCoordinateMappingReady =
        !self.context.presenter.landscapeWorkspaceActive ||
        [displayCoordinateMapping[@"resolved"] boolValue];
    NSUInteger layerCount = [readiness[@"layerCount"]
        respondsToSelector:@selector(unsignedIntegerValue)] ?
        [readiness[@"layerCount"] unsignedIntegerValue] : 0;
    NSDictionary<NSString *, id> *surfaceBinding = @{};
    BOOL liveSurfaceBinding = [self.context.presenter
        hasLiveSurfaceBindingForSession:coordinator.activeSession
                              diagnostics:&surfaceBinding];
    if (layerCount > 0 && liveSurfaceBinding && self.context.activeReport[@"firstRawRemoteLayerObservedAt"] == nil) {
        self.context.activeReport[@"firstRawRemoteLayerObservedAt"] = [NSDate date];
    }
    // 2026-11-30: the App's geometry report never comes from an App without
    // MeiFlow's App client (Settings; an App whose injection is switched
    // off). Its live native layers then stand in for the report; a report
    // from the expected Scene, once there is one, decides by itself.
    NSDate *firstNativeLayerAt =
        self.context.activeReport[@"firstRawRemoteLayerObservedAt"];
    NSTimeInterval nativeLayerAge = firstNativeLayerAt == nil ? 0.0 :
        -firstNativeLayerAt.timeIntervalSinceNow;
    BOOL clientWitnessExpected =
        MFShouldStartApplicationSceneClient(bundleIdentifier, @"app", YES);
    BOOL clientWitnessAbsenceAdmitted = !directNativeSceneViewHost &&
        MFSmallWindowClientWitnessAbsenceAdmitsNativeLayers(
            orientationConstrained,
            [clientGeometryWitness[@"exactIdentity"] boolValue],
            hostAspectMatches,
            [readiness[@"presenterReady"] boolValue] && layerCount > 0 &&
                liveSurfaceBinding,
            clientWitnessExpected,
            nativeLayerAge,
            MF_SMALL_WINDOW_CLIENT_WITNESS_GRACE_SECONDS);
    if (clientWitnessAbsenceAdmitted &&
        self.context.activeReport[@"clientWitnessAbsenceAdmittedAt"] == nil) {
        self.context.activeReport[@"clientWitnessAbsenceAdmittedAt"] =
            [NSDate date];
        NSLog(@"[MeiFlow] small-window surface-readiness event=client-witness-absent-native-layers-admitted bundle=%@ witnessExpected=%d waitedSeconds=%.2f layerCount=%lu poll=%lu",
              bundleIdentifier ?: @"",
              clientWitnessExpected,
              nativeLayerAge,
              (unsigned long)layerCount,
              (unsigned long)pollIndex);
        [self recordReportEvent:
            @"client-witness-absent-native-layers-admitted"
                        details:@{
            @"bundleIdentifier": bundleIdentifier ?: @"",
            @"pollIndex": @(pollIndex),
            @"clientWitnessExpected": @(clientWitnessExpected),
            @"secondsSinceFirstNativeLayer": @(nativeLayerAge),
            @"graceSeconds": @(MF_SMALL_WINDOW_CLIENT_WITNESS_GRACE_SECONDS),
            @"nativeHostSize": NSStringFromCGSize(nativeHostSize),
            @"clientGeometryWitness": clientGeometryWitness
        }
                       terminal:NO];
    }
    MFSmallWindowNativeSurfaceReadiness nativeReadiness =
        MFSmallWindowCalculateNativeSurfaceReadiness(
            orientationConstrained,
            clientWindowGeometryReady || clientWitnessAbsenceAdmitted,
            hostAspectMatches,
            self.context.nativeOrientationPresenterRefreshAttempted,
            self.context.nativeOrientationPresenterRefreshSucceeded,
            replacementLayerObserved,
            displayCoordinateMappingReady);
    BOOL nativeLayerGenerationReady =
        nativeReadiness.nativeLayerGenerationReady;
    BOOL nativeSurfaceReady = nativeReadiness.ready;
    NSDictionary<NSString *, id> *clientSurfaceEvidence =
        [surfaceBinding[@"clientSurfaceEvidence"]
            isKindOfClass:NSDictionary.class] ?
            surfaceBinding[@"clientSurfaceEvidence"] : @{};
    BOOL dualCanvasEvidenceOnly = [surfaceBinding[
        @"controllerOwnedDualCanvasEvidenceOnly"] boolValue];
    if (directNativeSceneViewHost &&
        (pollIndex == 0 || pollIndex == 1 || pollIndex == 5 ||
         pollIndex % 25 == 0)) {
        NSArray<NSString *> *viewClasses =
            [clientSurfaceEvidence[@"candidateViewClasses"]
                isKindOfClass:NSArray.class] ?
                clientSurfaceEvidence[@"candidateViewClasses"] : @[];
        NSArray<NSString *> *layerClasses =
            [clientSurfaceEvidence[@"candidateLayerClasses"]
                isKindOfClass:NSArray.class] ?
                clientSurfaceEvidence[@"candidateLayerClasses"] : @[];
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=controller-owned-dual-canvas-geometry-v147 bundle=%@ poll=%lu evidenceOnly=%d objectsAvailable=%d belongs=%d ownerVerified=%d rootClass=%@ rootFrame=%@ rootBounds=%@ rootCenter=%@ rootTransform=%@ rootWindow=%@ nativeClass=%@ nativeFrame=%@ nativeBounds=%@ nativeCenter=%@ nativeTransform=%@ nativeWindow=%@ nativeFrameInRoot=%@ nativeFrameInOverlay=%@ hostRevealed=0 businessMutation=0",
              bundleIdentifier ?: @"",
              (unsigned long)pollIndex,
              dualCanvasEvidenceOnly,
              [surfaceBinding[@"dualCanvasObjectsAvailable"] boolValue],
              [surfaceBinding[
                  @"nativeContentBelongsToControllerRoot"] boolValue],
              [surfaceBinding[@"controllerOwnerIdentityVerified"]
                  boolValue],
              surfaceBinding[@"expectedControllerRootViewClass"] ?: @"",
              surfaceBinding[@"controllerRootFrame"] ?: @"",
              surfaceBinding[@"controllerRootBounds"] ?: @"",
              surfaceBinding[@"controllerRootCenter"] ?: @"",
              surfaceBinding[@"controllerRootTransform"] ?: @"",
              surfaceBinding[@"controllerRootWindowToken"] ?: @"",
              surfaceBinding[@"nativeContentViewClass"] ?: @"",
              surfaceBinding[@"nativeContentFrame"] ?: @"",
              surfaceBinding[@"nativeContentBounds"] ?: @"",
              surfaceBinding[@"nativeContentCenter"] ?: @"",
              surfaceBinding[@"nativeContentTransform"] ?: @"",
              surfaceBinding[@"nativeContentWindowToken"] ?: @"",
              surfaceBinding[@"nativeContentFrameInControllerRoot"] ?: @"",
              surfaceBinding[@"nativeContentFrameInOverlay"] ?: @"");
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=controller-owned-content-surface-v147 bundle=%@ poll=%lu evidenceOnly=%d concreteRemoteLayer=%d heuristicLive=%d contractVerified=%d finalLiveBinding=%d available=%d descendantViews=%lu visibleViews=%lu descendantLayers=%lu visibleLayers=%lu visibleCandidates=%lu visibleCandidateLayers=%lu visibleContentsLayers=%lu candidateViews=%@ candidateLayers=%@ nativeRootConcrete=%d hostRevealed=0 businessMutation=0",
              bundleIdentifier ?: @"",
              (unsigned long)pollIndex,
              dualCanvasEvidenceOnly,
              [surfaceBinding[@"concreteRemoteLayerEvidence"]
                  boolValue],
              [surfaceBinding[@"heuristicClientSurfaceLive"] boolValue],
              [surfaceBinding[@"directRemoteSurfaceContractVerified"]
                  boolValue],
              liveSurfaceBinding,
              [clientSurfaceEvidence[@"available"] boolValue],
              (unsigned long)[clientSurfaceEvidence[
                  @"descendantViewCount"] unsignedIntegerValue],
              (unsigned long)[clientSurfaceEvidence[
                  @"visibleDescendantViewCount"] unsignedIntegerValue],
              (unsigned long)[clientSurfaceEvidence[
                  @"descendantLayerCount"] unsignedIntegerValue],
              (unsigned long)[clientSurfaceEvidence[
                  @"visibleDescendantLayerCount"] unsignedIntegerValue],
              (unsigned long)[clientSurfaceEvidence[
                  @"visibleClientCandidateCount"] unsignedIntegerValue],
              (unsigned long)[clientSurfaceEvidence[
                  @"visibleClientCandidateLayerCount"]
                      unsignedIntegerValue],
              (unsigned long)[clientSurfaceEvidence[
                  @"visibleContentsLayerCount"] unsignedIntegerValue],
              [viewClasses componentsJoinedByString:@"|"],
              [layerClasses componentsJoinedByString:@"|"],
              [surfaceBinding[
                  @"nativeRootLayerHasConcreteRemoteContent"] boolValue]);
    }
    NSArray<NSString *> *bindingFailureValues =
        [surfaceBinding[@"failureReasons"] isKindOfClass:NSArray.class] ?
            surfaceBinding[@"failureReasons"] : @[];
    NSMutableArray<NSString *> *boundedBindingFailures =
        [NSMutableArray array];
    for (id value in bindingFailureValues) {
        if ([value isKindOfClass:NSString.class] &&
            boundedBindingFailures.count < 12) {
            [boundedBindingFailures addObject:value];
        }
    }
    NSString *bindingFailures = boundedBindingFailures.count == 0 ? @"none" :
        [boundedBindingFailures componentsJoinedByString:@"|"];
    NSString *nativeEvidence = [NSString stringWithFormat:
        @"requiredAspect=%ld;directHost=%d;clientReady=%d;clientWindowReady=%d;clientActive=%d;clientExact=%d;clientFresh=%d;clientOrientation=%ld;clientOrientationMatch=%d;clientBounds=%@x%@;clientBoundsMatch=%d;clientBoundsRequired=%d;geometryGeneration=%@;nativeHost=%.3fx%.3f;hostAspectMatch=%d;layer=%@;refreshAttempted=%d;refreshInFlight=%d;refreshSucceeded=%d;replacementLayerObserved=%d;nativeLayerGenerationReady=%d;displayCoordinateMappingReady=%d;presenterReady=%d;layerCount=%lu;sessionReady=%d;liveBinding=%d;bindingFailures=%@;stagedGeometryReady=%d;hostRevealed=%d;nativeSurfaceReady=%d;expectedPresenter=%@;expectedHost=%@;presentationView=%@;shellHost=%@",
        (long)requiredAspect,
        directNativeSceneViewHost,
        clientWindowGeometryReady,
        clientWindowAspectMatches,
        [clientGeometryWitness[@"active"] boolValue],
        [clientGeometryWitness[@"exactIdentity"] boolValue],
        [clientGeometryWitness[@"fresh"] boolValue],
        (long)[clientGeometryWitness[@"interfaceOrientation"] integerValue],
        [clientGeometryWitness[@"orientationMatches"] boolValue],
        clientGeometryWitness[@"width"] ?: @0,
        clientGeometryWitness[@"height"] ?: @0,
        [clientGeometryWitness[@"boundsMatches"] boolValue],
        !directNativeSceneViewHost,
        clientGeometryWitness[@"geometryGeneration"] ?: @0,
        nativeHostSize.width,
        nativeHostSize.height,
        hostAspectMatches,
        currentLayerSignature ?: @"",
        self.context.nativeOrientationPresenterRefreshAttempted,
        self.context.nativeOrientationPresenterRefreshInFlight,
        self.context.nativeOrientationPresenterRefreshSucceeded,
        replacementLayerObserved,
        nativeLayerGenerationReady,
        displayCoordinateMappingReady,
        [readiness[@"presenterReady"] boolValue],
        (unsigned long)layerCount,
        [readiness[@"ready"] boolValue],
        liveSurfaceBinding,
        bindingFailures,
        stagedGeometryReady,
        self.context.activeHostRevealed,
        nativeSurfaceReady,
        surfaceBinding[@"expectedPresenterToken"] ?: @"",
        surfaceBinding[@"expectedHostToken"] ?: @"",
        surfaceBinding[@"presenterPresentationViewToken"] ?: @"",
        surfaceBinding[@"shellHostToken"] ?: @""];
    if (![nativeEvidence isEqualToString:
            self.context.nativeSurfaceEvidenceSignature]) {
        self.context.nativeSurfaceEvidenceSignature = nativeEvidence;
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=native-surface-state-v129 bundle=%@ poll=%lu %@ businessMutation=0",
              bundleIdentifier ?: @"",
              (unsigned long)pollIndex,
              nativeEvidence);
    }
    if (self.context.workspaceRouteReacquiredDuringFloatingOpen) {
        [self abortFloatingOpenForCoordinator:coordinator
                             bundleIdentifier:bundleIdentifier
                                        reason:@"workspace-reacquired-during-floating-open"
                                       details:@{
            @"pollIndex": @(pollIndex),
            @"readiness": readiness,
            @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
            @"workspaceAlreadyAuthoritative": @YES
        }
                             restoreFullscreen:NO];
        return;
    }
    BOOL firstClientLayerAvailable =
        [readiness[@"presenterReady"] boolValue] && layerCount > 0 &&
        liveSurfaceBinding && nativeSurfaceReady && stagedGeometryReady;
    if(firstClientLayerAvailable && self.context.activeReport[@"firstClientLayerObservedAt"]==nil) {
        self.context.activeReport[@"firstClientLayerObservedAt"]=[NSDate date];
        [self recordReportEvent:@"startup-first-live-layer-observed" details:@{
            @"elapsed":@(-[self.context.activeReport[@"startedAt"] timeIntervalSinceNow]),
            @"bootstrap":@(self.context.activeOpenUsesBootstrapHandoff),@"sourceReleased":@(self.context.surfaceLease.transferPhase==MFSmallWindowSurfaceTransferPhaseSourceReleased)} terminal:NO];
    }
    NSDictionary<NSString *, id> *displayWorkspaceContract =
        [self.context.presenter displayWorkspaceContractDiagnosticSnapshot];
    BOOL bootstrapSourceReleased =
        self.context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseSourceReleased;
    NSString *frontmostBundleIdentifier = nil;
    MFFrontmostApplicationResolutionState frontmostState =
        MFResolveFrontmostApplication(&frontmostBundleIdentifier, NULL);
    NSDictionary<NSString *, id> *underlayAuthorityDetails = nil;
    if (self.context.activeOpenUsesBootstrapHandoff &&
        self.context.bootstrapUnderlayCompetingOwnerObserved) {
        [self abortBootstrapUnderlayForBundleIdentifier:bundleIdentifier
                                                 reason:
            @"bootstrap-underlay-sticky-competing-owner"
                                                details:@{
            @"pollIndex": @(pollIndex),
            @"competingOwnerBundleIdentifier":
                self.context
                    .bootstrapUnderlayCompetingOwnerBundleIdentifier ?: @"",
            @"expectedUnderlay": [self bootstrapUnderlaySnapshot]
        }];
        return;
    }
    BOOL underlayAuthoritative =
        [self isExpectedBootstrapUnderlayAuthoritativeForFrontmostState:
                frontmostState
                                                  bundleIdentifier:
                frontmostBundleIdentifier ?: @""
                                                             details:
                &underlayAuthorityDetails];
    BOOL underlayIdentityDrift = self.context.bootstrapUnderlayKind ==
            MFSmallWindowBootstrapUnderlayKindApplication &&
        [underlayAuthorityDetails[@"bundleMatches"] boolValue] &&
        [underlayAuthorityDetails[@"identityComplete"] boolValue] &&
        ![underlayAuthorityDetails[@"identityExact"] boolValue];
    if (self.context.activeOpenUsesBootstrapHandoff &&
        underlayIdentityDrift) {
        [self recordReportEvent:
            @"bootstrap-underlay-identity-drift"
                        details:underlayAuthorityDetails ?: @{}
                       terminal:NO];
        [self abortBootstrapUnderlayForBundleIdentifier:bundleIdentifier
                                                 reason:
            @"bootstrap-underlay-identity-drift"
                                                details:
            underlayAuthorityDetails ?: @{}];
        return;
    }
    BOOL targetReacquiredAfterSourceRelease =
        self.context.activeOpenUsesBootstrapHandoff &&
        bootstrapSourceReleased &&
        frontmostState == MFFrontmostApplicationResolutionStateApplication &&
        [frontmostBundleIdentifier isEqualToString:bundleIdentifier];
    if (targetReacquiredAfterSourceRelease) {
        self.context.workspaceRouteReacquiredDuringFloatingOpen = YES;
        [self abortFloatingOpenForCoordinator:coordinator
                             bundleIdentifier:bundleIdentifier
                                        reason:
            @"workspace-reacquired-after-bootstrap-source-release"
                                       details:@{
            @"pollIndex": @(pollIndex),
            @"frontmostBundleIdentifier": frontmostBundleIdentifier ?: @"",
            @"frontmostState": @(frontmostState),
            @"sourceReleased": @YES,
            @"displayWorkspace": displayWorkspaceContract ?: @{}
        }
                             restoreFullscreen:NO];
        return;
    }
    BOOL finalDisplayBasisMatches =
        self.context.bootstrapHandoffExpectedDisplayBasisValid &&
        [displayWorkspaceContract[@"displayBasisStable"] boolValue] &&
        [displayWorkspaceContract[@"displayLandscape"] boolValue] ==
            self.context.bootstrapHandoffExpectedDisplayLandscape;
    BOOL finalPresentationCanvasReady =
        [displayWorkspaceContract[@"presentationCanvasReady"] boolValue];
    BOOL finalRevealSampleReady =
        self.context.activeOpenUsesBootstrapHandoff &&
        firstClientLayerAvailable && bootstrapSourceReleased &&
        finalDisplayBasisMatches && finalPresentationCanvasReady &&
        underlayAuthoritative;
    if (finalRevealSampleReady) {
        self.context.bootstrapHandoffAtomicRevealReadySampleCount = MIN(
            self.context.bootstrapHandoffAtomicRevealReadySampleCount + 1,
            (NSUInteger)2);
    } else {
        self.context.bootstrapHandoffAtomicRevealReadySampleCount = 0;
    }
    MFSmallWindowBootstrapRevealInputs bootstrapRevealInputs = {
        .bootstrapHandoffActive =
            self.context.activeOpenUsesBootstrapHandoff,
        .firstClientLayerAvailable = firstClientLayerAvailable,
        .sourceReleased = bootstrapSourceReleased,
        .displayBasisStable =
            [displayWorkspaceContract[@"displayBasisStable"] boolValue],
        .finalDisplayBasisMatches = finalDisplayBasisMatches,
        .finalPresentationCanvasReady = finalPresentationCanvasReady,
        .underlayAuthoritative = underlayAuthoritative,
        .consecutiveFinalReadySamples = (unsigned int)
            self.context.bootstrapHandoffAtomicRevealReadySampleCount,
        .hiddenGeometryPrepared =
            self.context.bootstrapHandoffFinalGeometryPrepared
    };
    MFSmallWindowBootstrapRevealDisposition bootstrapRevealDisposition =
        MFSmallWindowResolveBootstrapRevealDisposition(
            bootstrapRevealInputs);
    if (bootstrapRevealDisposition ==
            MFSmallWindowBootstrapRevealDispositionHoldHidden &&
        !self.context.bootstrapHandoffClientLayerHeldHidden) {
        self.context.bootstrapHandoffClientLayerHeldHidden = YES;
        [self recordReportEvent:@"bootstrap-client-layer-held-hidden"
                        details:@{
            @"bundleIdentifier": bundleIdentifier ?: @"",
            @"pollIndex": @(pollIndex),
            @"sourceReleased": @(bootstrapSourceReleased),
            @"finalDisplayBasisMatches": @(finalDisplayBasisMatches),
            @"finalPresentationCanvasReady": @(
                finalPresentationCanvasReady),
            @"underlayAuthoritative": @(underlayAuthoritative),
            @"underlayAuthority": underlayAuthorityDetails ?: @{},
            @"consecutiveFinalReadySamples": @(
                self.context.bootstrapHandoffAtomicRevealReadySampleCount),
            @"frontmostState": @(frontmostState),
            @"frontmostBundleIdentifier": frontmostBundleIdentifier ?: @"",
            @"displayWorkspace": displayWorkspaceContract ?: @{},
            @"surfaceBinding":
                MFCompactSurfaceBindingDiagnostics(surfaceBinding),
            @"hostRevealed": @NO,
            @"businessMutation": @"keep-existing-shell-hidden"
        }
                       terminal:NO];
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=bootstrap-client-layer-held-hidden bundle=%@ poll=%lu sourceReleased=%d displayBasisStable=%d finalDisplayBasisMatches=%d finalPresentationCanvasReady=%d underlayAuthoritative=%d consecutiveFinalReadySamples=%lu frontmost=%@ hostRevealed=0 fullScreenCoverUsed=0 snapshotUsed=0 businessMutation=keep-existing-shell-hidden",
              bundleIdentifier ?: @"",
              (unsigned long)pollIndex,
              bootstrapSourceReleased,
              [displayWorkspaceContract[@"displayBasisStable"] boolValue],
              finalDisplayBasisMatches,
              finalPresentationCanvasReady,
              underlayAuthoritative,
              (unsigned long)
                self.context.bootstrapHandoffAtomicRevealReadySampleCount,
              frontmostBundleIdentifier ?: @"");
    }
    BOOL bootstrapHiddenGeometryAwaiting = NO;
    if (bootstrapRevealDisposition ==
            MFSmallWindowBootstrapRevealDispositionPrepareHiddenGeometry) {
        NSDictionary<NSString *, id> *hiddenGeometry = nil;
        NSError *hiddenGeometryError = nil;
        BOOL prepared = [self.context.presenter
            prepareHiddenBootstrapDisplayWorkspaceForRequest:
                coordinator.activeRequest
                                  expectedDisplayLandscape:
                self.context.bootstrapHandoffExpectedDisplayLandscape
                                               diagnostics:&hiddenGeometry
                                                     error:&hiddenGeometryError];
        if (!prepared) {
            if ([hiddenGeometry[@"retryable"] boolValue]) {
                bootstrapHiddenGeometryAwaiting = YES;
                bootstrapRevealDisposition =
                    MFSmallWindowBootstrapRevealDispositionHoldHidden;
                if (pollIndex == 0 || pollIndex % 8 == 0) {
                    MFVerboseLog(@"[MeiFlow] small-window evidence stage=bootstrap-hidden-geometry-awaiting-v184 bundle=%@ poll=%lu geometry=%@ error=%@ hostRevealed=0 businessMutation=0",
                          bundleIdentifier ?: @"",
                          (unsigned long)pollIndex,
                          hiddenGeometry ?: @{},
                          hiddenGeometryError.localizedDescription ?: @"");
                }
            } else {
                [self recordReportEvent:
                    @"bootstrap-hidden-geometry-preparation-failed"
                                details:@{
                    @"bundleIdentifier": bundleIdentifier ?: @"",
                    @"pollIndex": @(pollIndex),
                    @"geometry": hiddenGeometry ?: @{},
                    @"error": hiddenGeometryError.localizedDescription ?: @"",
                    @"failClosed": @YES
                }
                               terminal:NO];
                [self abortFloatingOpenForCoordinator:coordinator
                                     bundleIdentifier:bundleIdentifier
                                                reason:
                    @"bootstrap-hidden-geometry-preparation-failed"
                                               details:@{
                    @"geometry": hiddenGeometry ?: @{},
                    @"error": hiddenGeometryError.localizedDescription ?: @""
                }
                                     restoreFullscreen:NO];
                return;
            }
        } else {
            self.context.bootstrapHandoffFinalGeometryPrepared = YES;
            displayWorkspaceContract = [self.context.presenter
                displayWorkspaceContractDiagnosticSnapshot];
            bootstrapRevealInputs.hiddenGeometryPrepared = true;
            bootstrapRevealInputs.displayBasisStable =
                [displayWorkspaceContract[@"displayBasisStable"] boolValue];
            bootstrapRevealInputs.finalDisplayBasisMatches =
                bootstrapRevealInputs.displayBasisStable &&
                [displayWorkspaceContract[@"displayLandscape"] boolValue] ==
                    self.context.bootstrapHandoffExpectedDisplayLandscape;
            bootstrapRevealInputs.finalPresentationCanvasReady =
                [displayWorkspaceContract[@"presentationCanvasReady"]
                    boolValue];
            bootstrapRevealDisposition =
                MFSmallWindowResolveBootstrapRevealDisposition(
                    bootstrapRevealInputs);
        }
    }
    BOOL bootstrapPreparedReveal = bootstrapRevealDisposition ==
        MFSmallWindowBootstrapRevealDispositionRevealPrepared;
    BOOL defaultReveal = bootstrapRevealDisposition ==
        MFSmallWindowBootstrapRevealDispositionUseDefaultReveal;
    BOOL revealAdmitted = firstClientLayerAvailable &&
        !self.context.activeHostRevealed &&
        (!self.context.presenter.hasNativeStartupView || [readiness[@"ready"] boolValue]) &&
        (defaultReveal || bootstrapPreparedReveal);
    if (revealAdmitted) {
        NSError *revealError = nil;
        MFSmallWindowRequest *request = coordinator.activeRequest;
        BOOL revealed = request != nil &&
            [self.context.presenter revealClientLayerForRequest:request
                                                  error:&revealError];
        if (!revealed) {
            [self recordReportEvent:@"client-layer-reveal-failed"
                            details:@{
                @"bundleIdentifier": bundleIdentifier,
                @"error": revealError.localizedDescription ?: @"",
                @"readiness": readiness,
                @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding)
            }
                           terminal:NO];
            [self abortFloatingOpenForCoordinator:coordinator
                                 bundleIdentifier:bundleIdentifier
                                            reason:@"client-layer-reveal-failed"
                                           details:@{
                @"readiness": readiness,
                @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
                @"error": revealError.localizedDescription ?: @""
            }
                                 restoreFullscreen:
                self.context.activeRequestStartedFromTargetFullscreen];
            return;
        }
        self.context.activeHostRevealed = YES;
        NSDate *rawLayerAt = self.context.activeReport[@"firstRawRemoteLayerObservedAt"];
        NSLog(@"[MeiFlow] startup-timing bundle=%@ openToReveal=%.3f gateToReveal=%.3f rawLayerToReveal=%.3f bootstrap=%d nativeReadinessRequired=1",
              bundleIdentifier, -[self.context.activeReport[@"startedAt"] timeIntervalSinceNow],
              -[self.context.activeReport[@"firstClientLayerObservedAt"] timeIntervalSinceNow],
              rawLayerAt == nil ? -1.0 : -rawLayerAt.timeIntervalSinceNow,
              self.context.activeOpenUsesBootstrapHandoff);
        if (bootstrapPreparedReveal) {
            MFVerboseLog(@"[MeiFlow] small-window evidence stage=bootstrap-atomic-reveal-v184 bundle=%@ poll=%lu sourceReleased=1 displayBasisStable=1 finalDisplayBasisMatches=1 finalPresentationCanvasReady=1 underlayAuthoritative=1 finalGeometryPrepared=1 hostRevealed=1 shell=%@ fullScreenCoverUsed=0 snapshotUsed=0 clientSurfaceRotationApplied=0 businessMutation=single-final-shell-reveal",
                  bundleIdentifier ?: @"",
                  (unsigned long)pollIndex,
                  [self.context.presenter diagnosticSnapshot]);
        }
        [self recordReportEvent:@"client-first-layer-revealed"
                        details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"pollIndex": @(pollIndex),
            @"readiness": readiness,
            @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
            @"orientationPolicy": orientationPolicy,
            @"nativeHostSize": NSStringFromCGSize(nativeHostSize),
            @"hostAspectMatches": @(hostAspectMatches),
            @"clientGeometryWitness": clientGeometryWitness,
            @"nativeLayerSignature": currentLayerSignature,
            @"replacementLayerObserved": @(replacementLayerObserved),
            @"nativeLayerGenerationReady": @(
                nativeLayerGenerationReady),
            @"displayCoordinateMappingReady": @(
                displayCoordinateMappingReady),
            @"nativeSurfaceReady": @(nativeSurfaceReady),
            @"geometryReconciliation": geometryReconciliation,
            @"representation": @{},
            @"representationHeldUntilStableSurface": @NO,
            @"shell": [self.context.presenter diagnosticSnapshot]
        }
                       terminal:NO];
    }
    displayWorkspaceContract = [self.context.presenter
        displayWorkspaceContractDiagnosticSnapshot];
    BOOL bootstrapAwaitingStableDisplayBasis =
        MFSmallWindowShouldAwaitStableDisplayBasisBeforeBootstrapCommit(
            self.context.activeOpenUsesBootstrapHandoff,
            [displayWorkspaceContract[@"displayBasisStable"] boolValue]);
    if (bootstrapAwaitingStableDisplayBasis &&
        (pollIndex == 0 || pollIndex % 8 == 0)) {
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=bootstrap-display-basis-awaiting-v183 bundle=%@ poll=%lu displayWorkspace=%@ hostRevealed=%d businessMutation=0",
              bundleIdentifier ?: @"",
              (unsigned long)pollIndex,
              displayWorkspaceContract ?: @{},
              self.context.activeHostRevealed);
    }
    BOOL stableReady = [readiness[@"ready"] boolValue] &&
        liveSurfaceBinding && nativeSurfaceReady &&
        self.context.activeHostRevealed &&
        (!self.context.activeOpenUsesBootstrapHandoff ||
        self.context.bootstrapHandoffFinalGeometryPrepared) &&
        !bootstrapAwaitingStableDisplayBasis;
    BOOL bootstrapAtomicRevealAwaiting =
        self.context.activeOpenUsesBootstrapHandoff &&
        firstClientLayerAvailable && !self.context.activeHostRevealed;
    if (stableReady) {
        [self recordReportEvent:@"client-surface-ready"
                        details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"pollIndex": @(pollIndex),
            @"readiness": readiness,
            @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
            @"orientationPolicy": orientationPolicy,
            @"nativeHostSize": NSStringFromCGSize(nativeHostSize),
            @"hostAspectMatches": @(hostAspectMatches),
            @"clientGeometryWitness": clientGeometryWitness,
            @"nativeLayerSignature": currentLayerSignature,
            @"replacementLayerObserved": @(replacementLayerObserved),
            @"displayCoordinateMappingReady": @(
                displayCoordinateMappingReady),
            @"nativeSurfaceReady": @(nativeSurfaceReady),
            @"geometryReconciliation": geometryReconciliation,
            @"displayWorkspaceContract": displayWorkspaceContract ?: @{},
            @"representation": @{},
            @"hostRevealed": @(self.context.activeHostRevealed)
        }
                       terminal:NO];
        {
            id<MFHostedSceneSession> committedSession =
                coordinator.activeSession;
            NSString *actualSceneToken = MFSmallWindowObjectToken(
                [committedSession respondsToSelector:@selector(sceneObject)] ?
                    committedSession.sceneObject : nil);
            NSString *actualHandleToken = MFSmallWindowObjectToken(
                [committedSession respondsToSelector:
                    @selector(sceneHandleObject)] ?
                    committedSession.sceneHandleObject : nil);
            NSString *actualProcessToken =
                MFSmallWindowSessionProcessToken(committedSession);
            NSString *expectedSceneToken =
                self.context.openTransaction.expectedSceneToken ?: @"";
            NSString *expectedHandleToken =
                self.context.openTransaction.expectedHandleToken ?: @"";
            NSString *expectedProcessToken =
                self.context.openTransaction.expectedClientProcessToken ?: @"";
            BOOL expectedExistingIdentity = expectedSceneToken.length > 0 ||
                expectedHandleToken.length > 0 ||
                expectedProcessToken.length > 0;
            BOOL exactExistingIdentity = !expectedExistingIdentity ||
                (expectedSceneToken.length > 0 &&
                 expectedHandleToken.length > 0 &&
                 expectedProcessToken.length > 0 &&
                 [expectedSceneToken isEqualToString:actualSceneToken] &&
                 [expectedHandleToken isEqualToString:actualHandleToken] &&
                 [expectedProcessToken isEqualToString:actualProcessToken]);
            if (!exactExistingIdentity) {
                [self recordReportEvent:
                    @"floating-owner-identity-drift-rejected"
                                details:@{
                    @"expectedSceneToken": expectedSceneToken,
                    @"expectedHandleToken": expectedHandleToken,
                    @"expectedProcessToken": expectedProcessToken,
                    @"actualSceneToken": actualSceneToken,
                    @"actualHandleToken": actualHandleToken,
                    @"actualProcessToken": actualProcessToken,
                    @"failClosed": @YES
                }
                               terminal:NO];
                [self abortFloatingOpenForCoordinator:coordinator
                                     bundleIdentifier:bundleIdentifier
                                                reason:
                    @"floating-owner-identity-drift"
                                               details:@{
                    @"expectedSceneToken": expectedSceneToken,
                    @"expectedHandleToken": expectedHandleToken,
                    @"expectedProcessToken": expectedProcessToken,
                    @"actualSceneToken": actualSceneToken,
                    @"actualHandleToken": actualHandleToken,
                    @"actualProcessToken": actualProcessToken
                }
                                     restoreFullscreen:
                    self.context.activeRequestStartedFromTargetFullscreen];
                return;
            }
            MFSmallWindowSurfaceCommitDisposition commitDisposition =
                MFSmallWindowSurfaceLeaseCommitDisposition(
                    [self.context surfaceLeasePointer],
                    MFSmallWindowSurfaceOwnerMeiFlowFloating,
                    self.context.activeOpenUsesSceneSurfaceHandoff);
            if (commitDisposition ==
                    MFSmallWindowSurfaceCommitDispositionWaitForSourceRelease) {
                if (pollIndex == 0 || pollIndex % 8 == 0) {
                    NSDictionary<NSString *, id> *leaseSnapshot =
                        MFSmallWindowSurfaceLeaseSnapshot(
                            [self.context surfaceLeasePointer],
                            self.context.surfaceLeaseBundleIdentifier);
                    [self recordReportEvent:
                        @"floating-surface-awaiting-source-release"
                                    details:@{
                        @"bundleIdentifier": bundleIdentifier,
                        @"pollIndex": @(pollIndex),
                        @"surfaceLease": leaseSnapshot,
                        @"hostRevealed": @YES,
                        @"surfaceBinding":
                            MFCompactSurfaceBindingDiagnostics(
                                surfaceBinding),
                        @"makeBeforeBreak": @YES,
                        @"businessMutation": @NO
                    }
                                   terminal:NO];
                    MFVerboseLog(@"[MeiFlow] small-window evidence stage=floating-surface-awaiting-source-release bundle=%@ poll=%lu leasePhase=%ld leaseGeneration=%llu surfaceReady=1 hostRevealed=1 businessMutation=0",
                          bundleIdentifier,
                          (unsigned long)pollIndex,
                          (long)self.context.surfaceLease.transferPhase,
                          (unsigned long long)
                              self.context.surfaceLease.generation);
                }
            } else {
                BOOL leaseCommitted = commitDisposition ==
                        MFSmallWindowSurfaceCommitDispositionCommit &&
                    MFSmallWindowSurfaceLeaseCommitTarget(
                        [self.context surfaceLeasePointer],
                        self.context.surfaceLease.generation);
                if (!leaseCommitted) {
                [self recordReportEvent:@"floating-surface-lease-commit-failed"
                                details:@{
                    @"bundleIdentifier": bundleIdentifier,
                    @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                        [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
                    @"hostRevealed": @YES,
                    @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding)
                }
                               terminal:NO];
                [self abortFloatingOpenForCoordinator:coordinator
                                     bundleIdentifier:bundleIdentifier
                                                reason:@"surface-lease-commit-failed"
                                               details:@{
                    @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding)
                }
                                     restoreFullscreen:
                    self.context.activeRequestStartedFromTargetFullscreen];
                return;
                }
                [self.context.openTransaction markCommittedAtDate:[NSDate date]];

                [self recordReportEvent:@"floating-surface-owner-committed"
                            details:@{
                @"bundleIdentifier": bundleIdentifier,
                @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                    [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
                @"exactExistingSceneOnly": @(
                    self.context.activeOpenUsesExactExistingScene),
                @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
                @"openTransaction": [self.context.openTransaction
                    diagnosticSnapshotAtDate:[NSDate date]],
                @"taskProtectionStartedAfterPresenterAttach": @YES
            }
                           terminal:NO];
                if (self.context.isTransitionInFlight &&
                    ![self.router workerDidCommitFloatingPresentation:self]) {
                    return;
                }
                NSDictionary<NSString *, id> *switcher =
                [[MFSceneTaskLifecycleBridge sharedBridge]
                    persistSwitcherTaskForSession:coordinator.activeSession
                                             reason:@"floating-surface-committed"
                                             policy:
                    MFSceneTaskPersistencePolicyEnsureSwitcherTaskExists];
                [self recordReportEvent:@"switcher-task-identity-synchronized"
                            details:switcher
                           terminal:NO];
                self.context.expectedDemotionScene = nil;
                self.context.expectedDemotionHandle = nil;
                self.context.expectedDemotionClientProcess = nil;
                self.context.workspaceRouteReacquiredDuringFloatingOpen = NO;
                if (self.context.activeOpenUsesBootstrapHandoff) {
                    BOOL coldBootstrap =
                        self.context.activeOpenUsesColdBootstrapHandoff;
                    NSDate *warmStartedAt =
                        self.context.bootstrapHandoffStartedAt;
                    NSTimeInterval evidenceElapsed = warmStartedAt == nil ?
                        0.0 : -warmStartedAt.timeIntervalSinceNow;
                    [self recordReportEvent:
                        @"bootstrap-handoff-floating-committed"
                                    details:@{
                        @"bundleIdentifier": bundleIdentifier,
                        @"elapsedSeconds": @(MAX(0.0, evidenceElapsed)),
                        @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                            [self.context surfaceLeasePointer],
                            self.context.surfaceLeaseBundleIdentifier),
                        @"sameSceneHandoff": @YES,
                        @"fullScreenCoverUsed": @NO,
                        @"genericDirectPresenterUsed": @NO
                    }
                                   terminal:NO];
                    NSLog(@"[MeiFlow] small-window evidence stage=bootstrap-handoff-floating-committed bundle=%@ elapsed=%.3f sameSceneHandoff=1 assignmentTimeHandoff=1 fullScreenCoverUsed=0 largeStartupPlaceholderUsed=0 genericDirectPresenterUsed=0 hostRevealed=1 businessMutation=production-owner-commit",
                          bundleIdentifier,
                          evidenceElapsed);
                    if (coldBootstrap) {
                        [self recordReportEvent:
                            @"cold-bootstrap-floating-committed"
                                        details:@{
                            @"bundleIdentifier": bundleIdentifier,
                            @"elapsedSeconds": @(
                                MAX(0.0, evidenceElapsed)),
                            @"sameSceneHandoff": @YES,
                            @"atomicRevealInherited": @YES,
                            @"surfaceLease":
                                MFSmallWindowSurfaceLeaseSnapshot(
                                    [self.context surfaceLeasePointer],
                                    self.context.surfaceLeaseBundleIdentifier)
                        }
                                       terminal:NO];
                        NSLog(@"[MeiFlow] small-window evidence stage=cold-bootstrap-floating-committed bundle=%@ elapsed=%.3f sameSceneHandoff=1 atomicRevealInherited=1 hostRevealed=1 businessMutation=shared-production-owner-commit",
                              bundleIdentifier,
                              evidenceElapsed);
                    }
                    [self cancelAnyBootstrapHandoffWithReason:
                        @"floating-committed"];
                }
                [self clearBootstrapUnderlayWithReason:
                    @"floating-committed"];
                self.context.activeOpenUsesSceneSurfaceHandoff = NO;
                self.context.surfaceReadinessGeneration += 1;
                self.context.surfaceReadinessScheduleGeneration += 1;
                self.context.surfaceReadinessStartedAt = nil;
            }
        }
        if (self.context.surfaceLease.transferPhase !=
                MFSmallWindowSurfaceTransferPhaseTargetAcquired) {
            return;
        }
    }
    if (pollIndex == 0 || pollIndex % 8 == 0) {
        [self recordReportEvent:@"client-surface-binding-observation"
                        details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"pollIndex": @(pollIndex),
            @"readiness": readiness,
            @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
            @"orientationPolicy": orientationPolicy,
            @"nativeHostSize": NSStringFromCGSize(nativeHostSize),
            @"hostAspectMatches": @(hostAspectMatches),
            @"clientGeometryWitness": clientGeometryWitness,
            @"nativeLayerSignature": currentLayerSignature,
            @"replacementLayerObserved": @(replacementLayerObserved),
            @"displayCoordinateMappingReady": @(
                displayCoordinateMappingReady),
            @"nativeSurfaceReady": @(nativeSurfaceReady),
            @"geometryReconciliation": geometryReconciliation,
            @"hostRevealed": @(self.context.activeHostRevealed)
        }
                       terminal:NO];
    }
    NSTimeInterval elapsed = self.context.surfaceReadinessStartedAt == nil ?
        0.0 : -self.context.surfaceReadinessStartedAt.timeIntervalSinceNow;
    NSTimeInterval maximumWaitSeconds = orientationConstrained ? 12.0 : 8.0;
    if (elapsed >= maximumWaitSeconds) {
        [self recordReportEvent:(self.context.activeHostRevealed ?
             @"client-interactive-timeout" : @"client-first-layer-timeout")
                        details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"pollIndex": @(pollIndex),
            @"readiness": readiness,
            @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
            @"orientationPolicy": orientationPolicy,
            @"nativeHostSize": NSStringFromCGSize(nativeHostSize),
            @"hostAspectMatches": @(hostAspectMatches),
            @"clientGeometryWitness": clientGeometryWitness,
            @"nativeLayerSignature": currentLayerSignature,
            @"replacementLayerObserved": @(replacementLayerObserved),
            @"displayCoordinateMappingReady": @(
                displayCoordinateMappingReady),
            @"nativeSurfaceReady": @(nativeSurfaceReady),
            @"nativeOrientationPresenterRefreshAttempted": @(
                self.context.nativeOrientationPresenterRefreshAttempted),
            @"maximumWaitSeconds": @(maximumWaitSeconds),
            @"elapsedSeconds": @(elapsed),
            @"geometryReconciliation": geometryReconciliation,
            @"representation": @{},
            @"hostRevealed": @(self.context.activeHostRevealed)
        }
                       terminal:NO];
        NSString *timeoutReason = bootstrapHiddenGeometryAwaiting ?
            @"bootstrap-hidden-geometry-timeout" :
            (bootstrapAtomicRevealAwaiting ?
                @"bootstrap-atomic-reveal-timeout" :
             (bootstrapAwaitingStableDisplayBasis ?
                @"bootstrap-display-basis-timeout" :
              (orientationConstrained && !nativeSurfaceReady ?
                @"client-native-orientation-surface-timeout" :
                @"client-live-surface-timeout")));
        [self abortFloatingOpenForCoordinator:coordinator
                             bundleIdentifier:bundleIdentifier
                                        reason:timeoutReason
                                       details:@{
            @"pollIndex": @(pollIndex),
            @"readiness": readiness,
            @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
            @"orientationPolicy": orientationPolicy,
            @"nativeHostSize": NSStringFromCGSize(nativeHostSize),
            @"hostAspectMatches": @(hostAspectMatches),
            @"clientGeometryWitness": clientGeometryWitness,
            @"nativeLayerSignature": currentLayerSignature,
            @"replacementLayerObserved": @(replacementLayerObserved),
            @"displayCoordinateMappingReady": @(
                displayCoordinateMappingReady),
            @"nativeSurfaceReady": @(nativeSurfaceReady),
            @"nativeOrientationPresenterRefreshAttempted": @(
                self.context.nativeOrientationPresenterRefreshAttempted),
            @"geometryReconciliation": geometryReconciliation,
            @"displayWorkspaceContract": displayWorkspaceContract ?: @{},
            @"bootstrapAtomicRevealAwaiting": @(
                bootstrapAtomicRevealAwaiting),
            @"bootstrapHiddenGeometryAwaiting": @(
                bootstrapHiddenGeometryAwaiting),
            @"hostRevealed": @(self.context.activeHostRevealed)
        }
                             restoreFullscreen:
            self.context.activeRequestStartedFromTargetFullscreen];
        return;
    }
    NSTimeInterval watchdogDelay = elapsed < 1.0 ? 0.05 :
        (elapsed < 3.0 ? 0.15 : 0.5);
    [self scheduleSurfaceReadinessForCoordinator:coordinator
                                bundleIdentifier:bundleIdentifier
                                      generation:generation
                                           delay:watchdogDelay];
}
