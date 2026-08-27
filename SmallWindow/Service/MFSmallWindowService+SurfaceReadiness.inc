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
        NSLog(@"[MeiFlow] small-window evidence stage=direct-host-client-witness-v143 bundle=%@ poll=%lu ready=%d active=%d exact=%d fresh=%d orientation=%ld orientationMatch=%d bounds=%@x%@ boundsMatch=%d boundsRequired=0 geometryAuthority=native-scene-view-reference-size businessMutation=0",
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
        NSLog(@"[MeiFlow] small-window evidence stage=opening-refresh-trigger-v120 bundle=%@ poll=%lu requiredAspect=%ld clientReady=%d clientWindowReady=%d clientActive=%d clientExact=%d clientFresh=%d clientOrientation=%ld clientOrientationMatch=%d clientBounds=%@x%@ clientBoundsMatch=%d geometryGeneration=%@ nativeHost=%.3fx%.3f hostAspectMatch=%d initialLayer=%@ businessMutation=0",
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
            NSLog(@"[MeiFlow] small-window evidence stage=opening-refresh-completion-v120 bundle=%@ success=%d error=%@ initialLayer=%@ replacementLayer=%@ replacementHost=%.3fx%.3f sameSceneIdentityVerified=%d systemBackgroundMutation=0 businessMutation=0",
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
            [self reconcileStartupPlaceholderForBundleIdentifier:bundleIdentifier
                                            nativeHostSize:nativeHostSize
                                                 presenter:
                self.context.presenter];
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
    MFSmallWindowNativeSurfaceReadiness nativeReadiness =
        MFSmallWindowCalculateNativeSurfaceReadiness(
            orientationConstrained,
            clientWindowGeometryReady,
            hostAspectMatches,
            self.context.nativeOrientationPresenterRefreshAttempted,
            self.context.nativeOrientationPresenterRefreshSucceeded,
            replacementLayerObserved,
            displayCoordinateMappingReady);
    BOOL nativeLayerGenerationReady =
        nativeReadiness.nativeLayerGenerationReady;
    BOOL nativeSurfaceReady = nativeReadiness.ready;
    NSUInteger layerCount = [readiness[@"layerCount"]
        respondsToSelector:@selector(unsignedIntegerValue)] ?
        [readiness[@"layerCount"] unsignedIntegerValue] : 0;
    NSDictionary<NSString *, id> *surfaceBinding = @{};
    BOOL liveSurfaceBinding = [self.context.presenter
        hasLiveSurfaceBindingForSession:coordinator.activeSession
                              diagnostics:&surfaceBinding];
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
        NSLog(@"[MeiFlow] small-window evidence stage=controller-owned-dual-canvas-geometry-v147 bundle=%@ poll=%lu evidenceOnly=%d objectsAvailable=%d belongs=%d ownerVerified=%d rootClass=%@ rootFrame=%@ rootBounds=%@ rootCenter=%@ rootTransform=%@ rootWindow=%@ nativeClass=%@ nativeFrame=%@ nativeBounds=%@ nativeCenter=%@ nativeTransform=%@ nativeWindow=%@ nativeFrameInRoot=%@ nativeFrameInOverlay=%@ hostRevealed=0 businessMutation=0",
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
        NSLog(@"[MeiFlow] small-window evidence stage=controller-owned-content-surface-v147 bundle=%@ poll=%lu evidenceOnly=%d concreteRemoteLayer=%d heuristicLive=%d contractVerified=%d finalLiveBinding=%d available=%d descendantViews=%lu visibleViews=%lu descendantLayers=%lu visibleLayers=%lu visibleCandidates=%lu visibleCandidateLayers=%lu visibleContentsLayers=%lu candidateViews=%@ candidateLayers=%@ nativeRootConcrete=%d hostRevealed=0 businessMutation=0",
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
        NSLog(@"[MeiFlow] small-window evidence stage=native-surface-state-v129 bundle=%@ poll=%lu %@ businessMutation=0",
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
    if (firstClientLayerAvailable && !self.context.activeHostRevealed) {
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
            @"representation": self.context.startupPlaceholderController.metadata ?: @{},
            @"representationHeldUntilStableSurface": @YES,
            @"shell": [self.context.presenter diagnosticSnapshot]
        }
                       terminal:NO];
    }
    BOOL stableReady = [readiness[@"ready"] boolValue] &&
        liveSurfaceBinding && nativeSurfaceReady &&
        self.context.activeHostRevealed;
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
            @"representation": self.context.startupPlaceholderController.metadata ?: @{},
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
                        @"floating-surface-awaiting-source-release-v164"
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
                    NSLog(@"[MeiFlow] small-window evidence stage=floating-surface-awaiting-source-release-v164 bundle=%@ poll=%lu leasePhase=%ld leaseGeneration=%llu surfaceReady=1 hostRevealed=1 businessMutation=0",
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
                [self hideStartupPlaceholderAnimated:YES];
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
            @"representation": self.context.startupPlaceholderController.metadata ?: @{},
            @"hostRevealed": @(self.context.activeHostRevealed)
        }
                       terminal:NO];
        [self abortFloatingOpenForCoordinator:coordinator
                             bundleIdentifier:bundleIdentifier
                                        reason:orientationConstrained &&
                                            !nativeSurfaceReady
                    ? @"client-native-orientation-surface-timeout"
                    : @"client-live-surface-timeout"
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

