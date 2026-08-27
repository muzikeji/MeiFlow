- (void)showStartupCoverForBundleIdentifier:(NSString *)bundleIdentifier
                          obscuresWorkspace:(BOOL)obscuresWorkspace {
    [self hideStartupCover];
    self.context.startupRepresentationMetadata = @{};
    NSInteger currentOrientation = UIInterfaceOrientationUnknown;
    BOOL currentOrientationResolved =
        MFResolveMainDisplayInterfaceOrientation(
            &currentOrientation, NULL);
    if (!obscuresWorkspace && currentOrientationResolved &&
        UIInterfaceOrientationIsLandscape(
            (UIInterfaceOrientation)currentOrientation)) {
        self.context.startupRepresentationMetadata = @{
            @"available": @NO,
            @"route": @"landscape-workspace-no-startup-cover",
            @"reason": @"underlay-remains-visible-until-native-host-ready"
        };
        return;
    }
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
    window.passThroughBackgroundView = obscuresWorkspace ? nil :
        rootController.view;
    NSDictionary<NSString *, id> *underlayDiagnostics = @{};
    UIView *underlayShield = nil;
    if (obscuresWorkspace) {
        underlayShield = MFStartupUnderlayShieldCreateView(
            scene, window, rootController.view.bounds, &underlayDiagnostics);
        if (underlayShield == nil) {
            window.hidden = YES;
            window.rootViewController = nil;
            self.context.startupRepresentationMetadata = @{
                @"available": @NO,
                @"route": @"complete-home-underlay-unavailable-v168",
                @"underlay": underlayDiagnostics ?: @{},
                @"visibleWorkspaceBootstrapAllowed": @NO,
                @"blackFallbackAllowed": @NO
            };
            return;
        }
        underlayShield.frame = rootController.view.bounds;
        underlayShield.autoresizingMask =
            UIViewAutoresizingFlexibleWidth |
            UIViewAutoresizingFlexibleHeight;
        [rootController.view addSubview:underlayShield];
    }
    self.context.startupCoverObscuresWorkspace = obscuresWorkspace;

    NSDictionary<NSString *, id> *orientationPolicy =
        MFSmallWindowInstalledOrientationPolicy(
            bundleIdentifier, currentOrientation);
    MFSmallWindowOrientationAspect targetAspect =
        (MFSmallWindowOrientationAspect)[
            orientationPolicy[@"aspectValue"] integerValue];
    CGSize estimatedNativeHostSize = bounds.size;
    if ([orientationPolicy[@"constrained"] boolValue] &&
        targetAspect != MFSmallWindowOrientationAspectUnresolved) {
        CGRect fixedBounds = UIScreen.mainScreen.fixedCoordinateSpace.bounds;
        MFSmallWindowOrientationSize oriented =
            MFSmallWindowOrientationSizeForAspect(
                (MFSmallWindowOrientationSize){
                    fixedBounds.size.width, fixedBounds.size.height},
                targetAspect);
        if (oriented.width > 0.0 && oriented.height > 0.0) {
            estimatedNativeHostSize = CGSizeMake(
                oriented.width, oriented.height);
        }
    }
    MFSmallWindowPresentationGeometry presentation =
        MFSmallWindowStartupPresentationGeometry(
            bundleIdentifier, bounds, window.safeAreaInsets,
            estimatedNativeHostSize);
    MFSmallWindowStartupRole startupRole =
        MFSmallWindowStartupRoleForContext(self.context);
    MFSmallWindowStartupRoleGeometry geometry =
        MFSmallWindowResolveStartupRoleGeometry(
            presentation, startupRole);
    if (!presentation.valid || !geometry.valid) {
        window.hidden = YES;
        window.rootViewController = nil;
        self.context.startupRepresentationMetadata = @{
            @"kind": @"unavailable-invalid-startup-role-geometry",
            @"bundleIdentifier": bundleIdentifier ?: @"",
            @"geometry": MFSmallWindowStartupGeometryMetadata(
                presentation, geometry, estimatedNativeHostSize,
                @"estimated")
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
            presentation, geometry, estimatedNativeHostSize, @"estimated");
    representationMetadata[@"geometryPreferenceKeys"] = @{
        @"scale": MFSmallWindowGlobalGeometryPreferenceKey(@"Scale"),
        @"centerXRatio":
            MFSmallWindowGlobalGeometryPreferenceKey(@"CenterXRatio"),
        @"centerYRatio":
            MFSmallWindowGlobalGeometryPreferenceKey(@"CenterYRatio")
    };
    representationMetadata[@"geometryStorageScope"] = @"global";
    representationMetadata[@"targetOrientationPolicy"] =
        orientationPolicy ?: @{};
    representationMetadata[@"workspacePrimaryObscured"] = @(
        obscuresWorkspace);
    representationMetadata[@"underlayShieldV168"] =
        underlayDiagnostics ?: @{};
    representationMetadata[@"underlayWindowCompositionAttempted"] =
        @(obscuresWorkspace);
    representationMetadata[@"blackFallbackAllowed"] = @NO;
    representationMetadata[@"transitionOnly"] = @(obscuresWorkspace);
    representationMetadata[@"legacyPerBundleGeometryFallbackEnabled"] = @YES;
    self.context.startupRepresentationMetadata =
        [representationMetadata copy];
    if (card == nil) {
        window.hidden = YES;
        window.rootViewController = nil;
        return;
    }
    card.userInteractionEnabled = NO;
    card.center = CGPointMake(geometry.contentCenter.x,
                              geometry.contentCenter.y);
    [rootController.view addSubview:card];
    card.alpha = 0.0;
    card.transform = CGAffineTransformMakeScale(
        geometry.roleScale * 0.94, geometry.roleScale * 0.94);
    window.hidden = NO;
    [UIView animateWithDuration:0.16 animations:^{
        card.alpha = 1.0;
        card.transform = CGAffineTransformMakeScale(
            geometry.roleScale, geometry.roleScale);
    }];
    self.context.startupCoverWindow = window;
    self.context.startupUnderlayShieldView = underlayShield;
    self.context.startupCoverContentView = card;
    self.context.startupCoverGeneration += 1;
    NSUInteger generation = self.context.startupCoverGeneration;
    NSTimeInterval maximumCoverDuration = obscuresWorkspace ?
        MFWorkspaceColdLaunchMaximumDuration + 7.0 : 14.0;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(maximumCoverDuration *
                                           NSEC_PER_SEC)),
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
    NSInteger currentOrientation = UIInterfaceOrientationUnknown;
    MFResolveMainDisplayInterfaceOrientation(&currentOrientation, NULL);
    NSDictionary<NSString *, id> *orientationPolicy =
        MFSmallWindowInstalledOrientationPolicy(
            bundleIdentifier, currentOrientation);
    MFSmallWindowOrientationAspect targetAspect =
        (MFSmallWindowOrientationAspect)[
            orientationPolicy[@"aspectValue"] integerValue];
    CGSize targetContentSize = nativeHostSize;
    if ([orientationPolicy[@"constrained"] boolValue] &&
        targetAspect != MFSmallWindowOrientationAspectUnresolved) {
        CGRect fixedBounds = UIScreen.mainScreen.fixedCoordinateSpace.bounds;
        MFSmallWindowOrientationSize oriented =
            MFSmallWindowOrientationSizeForAspect(
                (MFSmallWindowOrientationSize){
                    fixedBounds.size.width, fixedBounds.size.height},
                targetAspect);
        if (oriented.width > 0.0 && oriented.height > 0.0) {
            targetContentSize = CGSizeMake(oriented.width, oriented.height);
        }
    }
    MFSmallWindowPresentationGeometry presentation =
        MFSmallWindowStartupPresentationGeometry(
            bundleIdentifier, window.bounds, window.safeAreaInsets,
            targetContentSize);
    MFSmallWindowStartupRole startupRole =
        MFSmallWindowStartupRoleForContext(self.context);
    MFSmallWindowStartupRoleGeometry geometry =
        MFSmallWindowResolveStartupRoleGeometry(
            presentation, startupRole);
    if (!presentation.valid || !geometry.valid) {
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
        contentView.transform = CGAffineTransformMakeScale(
            geometry.roleScale, geometry.roleScale);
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
        presentation, geometry, targetContentSize,
        @"target-orientation-policy-reconciled");
    metadata[@"observedNativeHostSize"] =
        NSStringFromCGSize(nativeHostSize);
    metadata[@"targetOrientationPolicy"] = orientationPolicy ?: @{};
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

- (void)releaseWorkspaceBootstrapUnderlayCover {
    MFPassThroughWindow *window = self.context.startupCoverWindow;
    UIView *underlayShield = self.context.startupUnderlayShieldView;
    UIView *contentView = self.context.startupCoverContentView;
    UIView *rootView = window.rootViewController.view;
    if (window == nil || contentView == nil || rootView == nil ||
        !self.context.startupCoverObscuresWorkspace) {
        return;
    }
    [underlayShield removeFromSuperview];
    self.context.startupUnderlayShieldView = nil;
    rootView.backgroundColor = UIColor.clearColor;
    window.passThroughBackgroundView = rootView;
    self.context.startupCoverObscuresWorkspace = NO;
    NSMutableDictionary<NSString *, id> *metadata =
        [self.context.startupRepresentationMetadata mutableCopy] ?:
            [NSMutableDictionary dictionary];
    metadata[@"workspacePrimaryObscured"] = @NO;
    metadata[@"underlayCoverReleased"] = @YES;
    metadata[@"smallCardHeldUntilFloatingFirstLayer"] = @YES;
    self.context.startupRepresentationMetadata = [metadata copy];
    [self recordReportEvent:
        @"workspace-bootstrap-underlay-cover-released-v131"
                    details:@{
        @"windowToken": MFSmallWindowObjectToken(window),
        @"contentToken": MFSmallWindowObjectToken(contentView),
        @"fullScreenSnapshotRemoved": @YES,
        @"smallCardRetained": @YES,
        @"outsideInputPassThrough": @YES
    }
                   terminal:NO];
    NSLog(@"[MeiFlow] small-window evidence stage=workspace-bootstrap-underlay-cover-released-v131 window=%@ card=%@ fullScreenSnapshotRemoved=1 smallCardRetained=1 outsideInputPassThrough=1",
          MFSmallWindowObjectToken(window),
          MFSmallWindowObjectToken(contentView));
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
        self.context.startupUnderlayShieldView = nil;
        self.context.startupCoverContentView = nil;
        self.context.startupCoverObscuresWorkspace = NO;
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
                MFFlymeWindowPresentationModeStaged &&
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
            [self reconcileStartupCoverForBundleIdentifier:bundleIdentifier
                                            nativeHostSize:nativeHostSize
                                                 presenter:
                self.context.presenter];
        } else if (self.context.presenter.presentationMode ==
                MFFlymeWindowPresentationModeStaged) {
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
            @"representation": self.context.startupRepresentationMetadata ?: @{},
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
                self.context.activeOpenUsesWorkspaceColdLaunch = NO;
                self.context.workspaceActivationStartedWithExistingScene = NO;
                self.context.activeOpenUsesSceneSurfaceHandoff = NO;
                self.context.workspaceColdLaunchStartedAt = nil;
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
            @"representation": self.context.startupRepresentationMetadata ?: @{},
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
            @"underlayShieldPresent": @(
                self.context.startupUnderlayShieldView != nil),
            @"contentAlpha": @(self.context.startupCoverContentView == nil ? -1.0 :
                self.context.startupCoverContentView.alpha)
        }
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
