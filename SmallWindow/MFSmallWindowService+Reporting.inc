- (void)showStartupCoverForBundleIdentifier:(NSString *)bundleIdentifier {
    [self hideStartupCover];
    self.context.startupRepresentationMetadata = @{};
    UIWindowScene *scene = MFMainSpringBoardWindowScene();
    if (scene == nil) {
        return;
    }
    CGRect bounds = scene.coordinateSpace.bounds;
    if (CGRectIsEmpty(bounds)) {
        return;
    }
    MFPassThroughWindow *window = [[MFPassThroughWindow alloc]
        initWithWindowScene:scene];
    window.frame = bounds;
    window.backgroundColor = UIColor.clearColor;
    window.windowLevel = MFSmallWindowStartupRepresentationWindowLevel();
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    BOOL switcherOccluded = root.switcherVisualOcclusionActive;
    window.alpha = switcherOccluded ? 0.0 : 1.0;
    window.userInteractionEnabled = !switcherOccluded;
    UIViewController *rootController = [UIViewController new];
    rootController.view.backgroundColor = UIColor.clearColor;
    window.rootViewController = rootController;
    window.passThroughBackgroundView = rootController.view;

    CGSize estimatedNativeHostSize = bounds.size;
    MFSmallWindowLightweightGeometry geometry =
        MFSmallWindowStartupGeometry(
            bundleIdentifier,
            bounds,
            window.safeAreaInsets,
            estimatedNativeHostSize
        );
    if (!geometry.valid) {
        window.hidden = YES;
        window.rootViewController = nil;
        self.context.startupRepresentationMetadata = @{
            @"kind": @"unavailable-invalid-lightweight-geometry",
            @"bundleIdentifier": bundleIdentifier ?: @"",
            @"geometry": MFSmallWindowStartupGeometryMetadata(
                geometry, estimatedNativeHostSize, @"estimated")
        };
        return;
    }
    NSDictionary<NSString *, id> *metadata = nil;
    UIView *card = [self.launchRepresentationProvider
        representationViewForBundleIdentifier:bundleIdentifier
                                         frame:CGRectMake(
                                             0.0, 0.0,
                                             geometry.contentSize.width,
                                             geometry.contentSize.height)
                                      metadata:&metadata];
    NSMutableDictionary<NSString *, id> *representationMetadata =
        [metadata mutableCopy] ?: [NSMutableDictionary dictionary];
    representationMetadata[@"geometry"] =
        MFSmallWindowStartupGeometryMetadata(
            geometry, estimatedNativeHostSize, @"estimated");
    representationMetadata[@"geometryPreferenceKeys"] = @{
        @"scale": MFSmallWindowGlobalGeometryPreferenceKey(@"Scale"),
        @"centerXRatio":
            MFSmallWindowGlobalGeometryPreferenceKey(@"CenterXRatio"),
        @"centerYRatio":
            MFSmallWindowGlobalGeometryPreferenceKey(@"CenterYRatio")
    };
    representationMetadata[@"geometryStorageScope"] = @"global";
    representationMetadata[@"legacyPerBundleGeometryFallbackEnabled"] = @YES;
    self.context.startupRepresentationMetadata =
        [representationMetadata copy];
    if (card == nil) {
        window.hidden = YES;
        window.rootViewController = nil;
        return;
    }
    card.userInteractionEnabled = NO;
    CGRect targetContentFrame = MFSmallWindowCGRectFromGeometryRect(
        geometry.contentVisualFrame);
    card.center = CGPointMake(CGRectGetMidX(targetContentFrame),
                              CGRectGetMidY(targetContentFrame));
    [rootController.view addSubview:card];
    card.alpha = 0.0;
    card.transform = CGAffineTransformMakeScale(geometry.scale * 0.94,
                                                geometry.scale * 0.94);
    window.hidden = NO;
    [UIView animateWithDuration:0.16 animations:^{
        card.alpha = 1.0;
        card.transform = CGAffineTransformMakeScale(geometry.scale,
                                                    geometry.scale);
    }];
    self.context.startupCoverWindow = window;
    self.context.startupCoverContentView = card;
    self.context.startupCoverGeneration += 1;
    NSUInteger generation = self.context.startupCoverGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(10.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (self.context.startupCoverGeneration == generation) {
            [self hideStartupCover];
        }
    });
}

- (void)reconcileStartupCoverForBundleIdentifier:(NSString *)bundleIdentifier
                                  nativeHostSize:(CGSize)nativeHostSize
                                       presenter:
        (MFFlymeWindowShellPresenter *)presenter {
    MFPassThroughWindow *window = self.context.startupCoverWindow;
    UIView *contentView = self.context.startupCoverContentView;
    if (window == nil || contentView == nil || presenter == nil ||
        bundleIdentifier.length == 0 || nativeHostSize.width <= 0.0 ||
        nativeHostSize.height <= 0.0) {
        return;
    }
    MFSmallWindowLightweightGeometry geometry =
        MFSmallWindowStartupGeometry(
            bundleIdentifier,
            window.bounds,
            window.safeAreaInsets,
            nativeHostSize
        );
    if (!geometry.valid) {
        return;
    }

    NSDictionary<NSString *, id> *shell = [presenter diagnosticSnapshot];
    CGRect actualShellFrame = CGRectFromString(
        [shell[@"shellFrame"] isKindOfClass:NSString.class] ?
            shell[@"shellFrame"] : @"");
    CGRect expectedShellFrame = MFSmallWindowCGRectFromGeometryRect(
        geometry.shellVisualFrame);
    double shellFrameDelta = CGRectIsEmpty(actualShellFrame) ? INFINITY :
        MFSmallWindowGeometryRectMaximumDelta(
            MFSmallWindowGeometryRectFromCGRect(expectedShellFrame),
            MFSmallWindowGeometryRectFromCGRect(actualShellFrame)
        );
    // The attached presenter is authoritative for this exact transition. Use
    // its already-staged shell origin as a final bridge if UIKit reported a
    // different safe-area value between the two sibling windows. Width,
    // height and scale still come from the shared pure geometry contract.
    CGRect targetContentFrame = MFSmallWindowCGRectFromGeometryRect(
        geometry.contentVisualFrame);
    BOOL usedAttachedShellOrigin = !CGRectIsEmpty(actualShellFrame) &&
        isfinite(actualShellFrame.origin.x) &&
        isfinite(actualShellFrame.origin.y);
    if (usedAttachedShellOrigin) {
        targetContentFrame.origin = actualShellFrame.origin;
    }
    CGRect frameBeforeReconcile = contentView.frame;
    [contentView.layer removeAllAnimations];
    [UIView performWithoutAnimation:^{
        contentView.bounds = CGRectMake(
            0.0, 0.0,
            geometry.contentSize.width,
            geometry.contentSize.height
        );
        contentView.center = CGPointMake(CGRectGetMidX(targetContentFrame),
                                         CGRectGetMidY(targetContentFrame));
        contentView.transform = CGAffineTransformMakeScale(geometry.scale,
                                                           geometry.scale);
        contentView.alpha = 1.0;
        [contentView setNeedsLayout];
        [contentView layoutIfNeeded];
    }];

    double coverFrameDelta = MFSmallWindowGeometryRectMaximumDelta(
        MFSmallWindowGeometryRectFromCGRect(targetContentFrame),
        MFSmallWindowGeometryRectFromCGRect(contentView.frame)
    );
    double reconciliationDelta = MFSmallWindowGeometryRectMaximumDelta(
        MFSmallWindowGeometryRectFromCGRect(frameBeforeReconcile),
        MFSmallWindowGeometryRectFromCGRect(targetContentFrame)
    );
    BOOL aligned = isfinite(shellFrameDelta) &&
        shellFrameDelta <= MFSmallWindowStartupFrameAlignmentTolerance &&
        coverFrameDelta <= MFSmallWindowStartupFrameAlignmentTolerance;
    NSDictionary<NSString *, id> *alignment = @{
        @"targetContentFrame": NSStringFromCGRect(targetContentFrame),
        @"actualCoverFrame": NSStringFromCGRect(contentView.frame),
        @"expectedShellFrame": NSStringFromCGRect(expectedShellFrame),
        @"actualShellFrame": NSStringFromCGRect(actualShellFrame),
        @"coverFrameDeltaMaxPoints": @(coverFrameDelta),
        @"shellFrameDeltaMaxPoints": isfinite(shellFrameDelta) ?
            @(shellFrameDelta) : @(-1.0),
        @"estimatedToNativeFrameDeltaMaxPoints": @(reconciliationDelta),
        @"alignmentTolerancePoints": @(
            MFSmallWindowStartupFrameAlignmentTolerance),
        @"aligned": @(aligned),
        @"targetOriginSource": usedAttachedShellOrigin ?
            @"attached-presenter-shell" : @"shared-geometry",
        @"reusedExistingRepresentationView": @YES,
        @"createdSecondCard": @NO
    };
    NSMutableDictionary<NSString *, id> *metadata =
        [self.context.startupRepresentationMetadata mutableCopy] ?:
            [NSMutableDictionary dictionary];
    metadata[@"geometry"] = MFSmallWindowStartupGeometryMetadata(
        geometry, nativeHostSize, @"native-host-reconciled");
    metadata[@"alignment"] = alignment;
    self.context.startupRepresentationMetadata = [metadata copy];
    NSLog(@"[MeiFlow] startup-representation geometry bundle=%@ aligned=%d coverDelta=%.3f shellDelta=%.3f estimatedDelta=%.3f target=%@ shell=%@",
          bundleIdentifier,
          aligned,
          coverFrameDelta,
          isfinite(shellFrameDelta) ? shellFrameDelta : -1.0,
          reconciliationDelta,
          NSStringFromCGRect(targetContentFrame),
          NSStringFromCGRect(actualShellFrame));
    [self recordReportEvent:@"startup-representation-geometry-reconciled"
                    details:@{
        @"bundleIdentifier": bundleIdentifier,
        @"geometry": metadata[@"geometry"] ?: @{},
        @"alignment": alignment
    }
                   terminal:NO];
}

- (void)hideStartupCover {
    [self hideStartupCoverAnimated:NO];
}

- (void)hideStartupCoverAnimated:(BOOL)animated {
    self.context.startupCoverGeneration += 1;
    NSUInteger generation = self.context.startupCoverGeneration;
    MFPassThroughWindow *window = self.context.startupCoverWindow;
    UIView *contentView = self.context.startupCoverContentView;
    void (^cleanup)(void) = ^{
        if (self.context.startupCoverGeneration != generation ||
            self.context.startupCoverWindow != window) {
            return;
        }
        window.hidden = YES;
        window.rootViewController = nil;
        self.context.startupCoverWindow = nil;
        self.context.startupCoverContentView = nil;
    };
    if (!animated || window == nil || contentView == nil) {
        cleanup();
        return;
    }
    // The real shell performs its bounded first-layer reveal behind this
    // representation. Hold the exact matching frame until that animation has
    // settled, then fade only the representation away. This prevents two
    // differently-scaled cards from being visible at once without weakening
    // the stable-surface or SurfaceLease commit gates.
    [UIView animateWithDuration:0.16
                          delay:0.24
                        options:UIViewAnimationOptionBeginFromCurrentState |
                                UIViewAnimationOptionCurveEaseOut
                     animations:^{
        contentView.alpha = 0.0;
    } completion:^(__unused BOOL finished) {
        cleanup();
    }];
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
    NSUInteger layerCount = [readiness[@"layerCount"]
        respondsToSelector:@selector(unsignedIntegerValue)] ?
        [readiness[@"layerCount"] unsignedIntegerValue] : 0;
    NSDictionary<NSString *, id> *surfaceBinding = @{};
    BOOL liveSurfaceBinding = [self.context.presenter
        hasLiveSurfaceBindingForSession:coordinator.activeSession
                              diagnostics:&surfaceBinding];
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
        liveSurfaceBinding;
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
                self.context.activeOpenUsesExactExistingScene];
            return;
        }
        self.context.activeHostRevealed = YES;
        [self recordReportEvent:@"client-first-layer-revealed"
                        details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"pollIndex": @(pollIndex),
            @"readiness": readiness,
            @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
            @"representation": self.context.startupRepresentationMetadata ?: @{},
            @"representationHeldUntilStableSurface": @YES,
            @"shell": [self.context.presenter diagnosticSnapshot]
        }
                       terminal:NO];
    }
    BOOL stableReady = [readiness[@"ready"] boolValue] &&
        liveSurfaceBinding && self.context.activeHostRevealed;
    if (stableReady) {
        [self recordReportEvent:@"client-surface-ready"
                        details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"pollIndex": @(pollIndex),
            @"readiness": readiness,
            @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
            @"representation": self.context.startupRepresentationMetadata ?: @{},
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
                    self.context.activeOpenUsesExactExistingScene];
                return;
            }
            BOOL leaseCommitted =
                self.context.surfaceLease.transferPhase ==
                    MFSmallWindowSurfaceTransferPhaseSourceReleased &&
                self.context.surfaceLease.targetOwner ==
                    MFSmallWindowSurfaceOwnerMeiFlowFloating &&
                MFSmallWindowSurfaceLeaseCommitTarget(
                    [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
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
                    self.context.activeOpenUsesExactExistingScene];
                return;
            }
            [self.context.openTransaction markCommittedAtDate:[NSDate date]];
            [self hideStartupCoverAnimated:YES];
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
                [[MFSmallWindowTaskBridge sharedBridge]
                    persistSwitcherTaskForSession:coordinator.activeSession
                                             reason:@"floating-surface-committed"
                                             policy:
                    MFSmallWindowTaskPersistencePolicyEnsureSwitcherTaskExists];
            [self recordReportEvent:@"switcher-task-identity-synchronized"
                            details:switcher
                           terminal:NO];
            self.context.expectedDemotionScene = nil;
            self.context.expectedDemotionHandle = nil;
            self.context.expectedDemotionClientProcess = nil;
            self.context.workspaceRouteReacquiredDuringFloatingOpen = NO;
        }
        return;
    }
    if (pollIndex == 0 || pollIndex % 10 == 0) {
        [self recordReportEvent:@"client-surface-binding-observation"
                        details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"pollIndex": @(pollIndex),
            @"readiness": readiness,
            @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
            @"hostRevealed": @(self.context.activeHostRevealed)
        }
                       terminal:NO];
    }
    if (pollIndex + 1 >= 160) {
        [self recordReportEvent:(self.context.activeHostRevealed ?
             @"client-interactive-timeout" : @"client-first-layer-timeout")
                        details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"pollIndex": @(pollIndex),
            @"readiness": readiness,
            @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
            @"representation": self.context.startupRepresentationMetadata ?: @{},
            @"hostRevealed": @(self.context.activeHostRevealed)
        }
                       terminal:NO];
        [self abortFloatingOpenForCoordinator:coordinator
                             bundleIdentifier:bundleIdentifier
                                        reason:@"client-live-surface-timeout"
                                       details:@{
            @"pollIndex": @(pollIndex),
            @"readiness": readiness,
            @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
            @"hostRevealed": @(self.context.activeHostRevealed)
        }
                             restoreFullscreen:
            self.context.activeOpenUsesExactExistingScene];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(0.05 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self waitForSurfaceForCoordinator:coordinator
                          bundleIdentifier:bundleIdentifier
                                generation:generation
                                 pollIndex:pollIndex + 1];
    });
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
        [self.reportStore enqueueReport:snapshot terminal:YES];
    } else {
        [self requestRootActiveSessionIndexPersist];
    }
}

- (void)requestRootActiveSessionIndexPersist {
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
    if (root.rootActiveSessionIndexPersistScheduled) {
        return;
    }
    root.rootActiveSessionIndexPersistScheduled = YES;
    root.rootActiveSessionIndexPersistGeneration += 1;
    NSUInteger generation =
        root.rootActiveSessionIndexPersistGeneration;
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MFRootActiveSessionIndexPersistCoalescingInterval *
                  NSEC_PER_SEC)
    ), dispatch_get_main_queue(), ^{
        if (!root.rootActiveSessionIndexPersistScheduled ||
            root.rootActiveSessionIndexPersistGeneration != generation) {
            return;
        }
        root.rootActiveSessionIndexPersistScheduled = NO;
        [root persistRootActiveSessionIndex];
    });
}

- (NSDictionary<NSString *, id> *)compactActiveSessionEntryForRecord:
        (MFSmallWindowSessionRecord *)record {
    MFSmallWindowService *worker = self.workersByBundle[record.bundleIdentifier];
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
                @"homeUnderlay": @(context.homeUnderlayGeneration),
                @"workspaceOpen": @(context.workspaceOpenGeneration),
                @"workspaceHandoff": @(context.workspaceHandoffGeneration),
                @"closeOwner": @(context.closeOwnerGeneration),
                @"startupCover": @(context.startupCoverGeneration)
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
        self.sessionRegistry.records ?: @[];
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
        self.sessionRegistry.diagnosticSnapshot ?: @{};
    return @{
        @"schemaVersion": MFMeiFlowReportSchema,
        @"packageVersion": MFMeiFlowVersion,
        @"reportKind": @"root-active-session-index",
        @"generatedAt": [NSDate date],
        @"status": self.routerTransitionInFlight ?
            @"router-transition-in-flight" : @"stable",
        @"sizeTargetBytes": @(256 * 1024),
        @"router": @{
            @"transitionInFlight": @(self.routerTransitionInFlight),
            @"transitionBundleIdentifier":
                self.routerTransitionBundleIdentifier ?: @"",
            @"transitionGeneration":
                @(self.routerTransitionGeneration),
            @"transitionRequiresGeneration":
                @(self.routerTransitionRequiresGeneration),
            @"pendingOpenCount": @(self.pendingOpenRequests.count),
            @"pendingCloseCount": @(self.pendingCloseRequests.count),
            @"pendingLauncherIntentPresent": @(
                self.pendingLauncherIntent != nil),
            @"pendingLauncherIntentGeneration":
                self.pendingLauncherIntent[@"intentGeneration"] ?: @0,
            @"pendingLauncherIntentBundleIdentifier":
                self.pendingLauncherIntent[@"bundleIdentifier"] ?: @"",
            @"pendingLauncherIntentSource":
                self.pendingLauncherIntent[@"source"] ?: @0,
            @"pendingLauncherIntentDrainScheduled": @(
                self.pendingLauncherIntentDrainScheduled),
            @"manualClosePolicy": @"immediate-scene-background",
            @"lockStateRecoveryWitnessArmed": @(
                self.lockStateRecoveryWitnessArmed),
            @"lockStateRecoveryInFlight": @(
                self.lockStateRecoveryInFlight),
            @"lockStateRecoveryVisualFreezeActive": @(
                self.lockStateRecoveryVisualFreezeActive),
            @"lockStateRecoveryVisualFreezeSequence": @(
                self.lockStateRecoveryVisualFreezeSequence),
            @"lockStateRecoveryPendingWitnessCount": @(
                self.pendingLockStateRecoveryWitnesses.count),
            @"pendingLauncherInteractionEventCount":
                @(self.pendingLauncherInteractionEvents.count),
            @"switcherVisualOcclusionActive": @(
                self.switcherVisualOcclusionActive),
            @"visibleSwitcherWindowToken":
                MFSmallWindowObjectToken(self.visibleSwitcherWindow),
            @"visibleSwitcherWindowLevel": @(
                self.visibleSwitcherWindow == nil ? -1.0 :
                self.visibleSwitcherWindow.windowLevel),
            @"pendingInteractiveReplacementBundleIdentifier":
                self.pendingInteractiveReplacementBundleIdentifier ?: @"",
            @"fullscreenTargetBundleIdentifier":
                self.fullscreenTargetBundleIdentifier ?: @""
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
            [[MFScenePresenterOwnerObserver sharedObserver]
                diagnosticSnapshot],
        @"keyboardCarrier":
            [[MFKeyboardCarrierController sharedController]
                diagnosticSnapshot],
        @"globalLauncher":
            [self.launcherController diagnosticSnapshot],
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
    MFSmallWindowSessionRecord *record = self.sessionRegistry.interactiveRecord;
    MFSmallWindowService *worker =
        self.workersByBundle[record.bundleIdentifier ?: @""];
    MFSmallWindowSessionContext *context = worker.context;
    MFSmallWindowCoordinator *coordinator = context.coordinator;
    MFFlymeWindowShellPresenter *presenter = context.presenter;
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
        !self.routerTransitionInFlight && record != nil &&
        worker != nil && context != nil && coordinator != nil &&
        presenter != nil && session != nil &&
        record.presentation ==
            MFSmallWindowSessionPresentationLightweight &&
        !record.isTransitionInFlight && !context.isTransitionInFlight &&
        record.sessionContext == context && record.coordinator == coordinator &&
        record.presenter == presenter &&
        coordinator.state == MFSmallWindowStateLightweight &&
        presenter.presentationMode ==
            MFFlymeWindowPresentationModeLightweight &&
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
    if ([self.keyboardExternalizationFingerprint isEqualToString:fingerprint]) {
        return;
    }
    self.keyboardExternalizationFingerprint = fingerprint;
    self.keyboardExternalizationGeneration += 1;
    [MFBridgeTransport publishKeyboardExternalizationStateDictionary:@{
        @"bundleIdentifier": bundleIdentifier ?: @"",
        @"sceneIdentifier": sceneIdentifier ?: @"",
        @"active": @(active),
        @"generation": @(self.keyboardExternalizationGeneration),
        @"publishedAt": [NSDate date]
    }];
    NSLog(@"[MeiFlow] small-window keyboard-externalization stage=reconciled enabled=%d active=%d bundle=%@ scene=%@ generation=%llu reason=%@",
          externalizationEnabled,
          active,
          bundleIdentifier ?: @"",
          sceneIdentifier ?: @"",
          self.keyboardExternalizationGeneration,
          reason ?: @"");
}

- (void)persistRootActiveSessionIndex {
    if (!self.routerMode) {
        [self.router persistRootActiveSessionIndex];
        return;
    }
    // Explicit stable/terminal state writes supersede any pending diagnostic
    // coalescing window. The delayed block observes the new generation and
    // cannot overwrite this newer state.
    self.rootActiveSessionIndexPersistGeneration += 1;
    self.rootActiveSessionIndexPersistScheduled = NO;
    [self reconcileKeyboardExternalizationStateForReason:
        @"active-session-index-persist"];
    NSDictionary<NSString *, id> *snapshot =
        [self rootActiveSessionIndexSnapshot];
    if (snapshot.count > 0) {
        [self.reportStore enqueueReport:snapshot terminal:NO];
    }
}

- (void)beginReportForBundleIdentifier:(NSString *)bundleIdentifier
                                source:(MFSmallWindowRequestSource)source {
    self.context.activeReportEvents = [NSMutableArray array];
    self.context.activeReportTerminal = NO;
    self.context.activeReport = [@{
        @"schemaVersion": MFMeiFlowReportSchema,
        @"packageVersion": MFMeiFlowVersion,
        @"businessLogicBaseline": @"bundle-context-registry-two-floating-one-large-same-scene-owner-handoff",
        @"requestIdentifier": NSUUID.UUID.UUIDString,
        @"source": MFSmallWindowRequestSourceName(source),
        @"targetBundleIdentifier": bundleIdentifier,
        @"startedAt": [NSDate date],
        @"status": @"opening",
        @"containsNotificationContent": @NO,
        @"diagnosticOnlyBuild": @NO,
        @"surfaceTimelineIntervalSeconds": @0.05,
        @"surfaceTimelineDurationSeconds": @6.0,
        @"surfaceTimelineStopsAtOpenCommit": @YES,
        @"globalLauncher": [self.launcherController diagnosticSnapshot],
        @"scenePresenterOwnerObserver":
            [[MFScenePresenterOwnerObserver sharedObserver]
                diagnosticSnapshot],
        @"taskBridge": [[MFSmallWindowTaskBridge sharedBridge]
            diagnosticSnapshot],
        @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
            [self.context surfaceLeasePointer],
            self.context.surfaceLeaseBundleIdentifier
        ),
        @"openTransaction": [self.context.openTransaction
            diagnosticSnapshotAtDate:[NSDate date]],
        @"reportStore": @{
            @"currentReportPath": self.reportStore.currentReportPath ?: @"",
            @"historyReportPath": self.reportStore.historyReportPath ?: @"",
            @"maximumCurrentBytes": @(self.reportStore.maximumCurrentBytes),
            @"maximumHistoryBytes": @(self.reportStore.maximumHistoryBytes),
            @"maximumHistoryEntries": @(self.reportStore.maximumHistoryEntries),
            @"writesAreAsynchronous": @YES
        }
    } mutableCopy];
    self.context.surfaceTimelineSamples = [NSMutableArray array];
    // Launcher events are produced by the global root controller. The newly
    // admitted worker atomically drains that queue and binds only the gesture
    // whose explicit selection/commit tag matches this immutable bundle.
    NSMutableArray<NSDictionary<NSString *, id> *> *launcherQueue =
        self.router != nil ? self.router.pendingLauncherInteractionEvents :
                             self.pendingLauncherInteractionEvents;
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

- (void)recordReportEvent:(NSString *)event
                  details:(NSDictionary<NSString *, id> *)details
                 terminal:(BOOL)terminal {
    if (self.context.activeReport == nil || self.context.activeReportTerminal ||
        event.length == 0) {
        return;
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
        // Seal the request immediately after enqueueing its terminal snapshot.
        // Late Home/Workspace callbacks belong to the old generation and must
        // never overwrite the persisted terminal status.
        self.context.activeReportTerminal = YES;
        self.context.activeReport = nil;
        self.context.activeReportEvents = nil;
        [self.context.surfaceTimelineSamples removeAllObjects];
        if (!activePresentationRemains) {
            [self.launcherController setHiddenForActiveWindow:NO];
            if (resetsTerminalTransaction) {
                [self.context.openTransaction resetToIdle];
            }
        }
        [self.router worker:self didReachTerminalEvent:event];
    }
}

- (void)sampleSurfaceTimelineForCoordinator:
        (MFSmallWindowCoordinator *)coordinator
                           presenter:(MFFlymeWindowShellPresenter *)presenter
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
        @"startupCover": @{
            @"available": @(self.context.startupCoverWindow != nil),
            @"hidden": @(self.context.startupCoverWindow == nil ? YES :
                self.context.startupCoverWindow.hidden),
            @"windowAlpha": @(self.context.startupCoverWindow == nil ? -1.0 :
                self.context.startupCoverWindow.alpha),
            @"windowInteractionEnabled": @(
                self.context.startupCoverWindow != nil &&
                self.context.startupCoverWindow.userInteractionEnabled),
            @"contentAlpha": @(self.context.startupCoverContentView == nil ? -1.0 :
                self.context.startupCoverContentView.alpha)
        }
    }];
    if (openCommitted) {
        // Preserve one final committed sample, then stop the production
        // 50ms diagnostic loop. Stable owners are covered by lifecycle events
        // and explicit root-index writes; continuing to 120 samples only
        // repeats private Scene/Surface/Shell traversal on SpringBoard main.
        [self persistActiveReport];
        return;
    }
    if (sampleIndex % 20 == 0) {
        [self persistActiveReport];
    }
    if (sampleIndex + 1 >= 120) {
        [self persistActiveReport];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(0.05 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self sampleSurfaceTimelineForCoordinator:coordinator
                                         presenter:presenter
                                  bundleIdentifier:bundleIdentifier
                                        generation:generation
                                       sampleIndex:sampleIndex + 1];
    });
}
