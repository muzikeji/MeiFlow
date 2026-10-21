- (BOOL)allowsFullscreenBarrageForBundleIdentifier:(NSString *)bundleIdentifier {
    if (!NSThread.isMainThread || !self.routerMode || bundleIdentifier.length == 0) return NO;
    NSString *frontmost = nil;
    if (MFResolveFrontmostApplication(&frontmost, NULL) != MFFrontmostApplicationResolutionStateApplication ||
        ![frontmost isEqualToString:bundleIdentifier] ||
        MFResolveMainDisplayOrientation(NULL) != MFMainDisplayOrientationResolutionStateLandscape) return NO;
    BOOL switcherResolved = NO;
    if (MFSystemAppSwitcherIsActive(&switcherResolved, NULL)) return NO;
    MFSmallWindowService *worker = [self.routingComponent serviceFacadeForBundleIdentifier:bundleIdentifier];
    if (worker == nil) return YES;
    MFSmallWindowSessionRecord *record = [self.routingComponent.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
    return record.workspaceFullRetained && !record.isTransitionInFlight && !worker.context.isTransitionInFlight;
}

+ (instancetype)sharedService {
    static MFSmallWindowService *service;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        service = [self new];
        service.routerComponent =
            [[MFSmallWindowRouter alloc] initWithMaximumFloatingSessionCount:3];
        service.routerComponent.delegate = service;
        service.routingComponent.launcherController = [MFSmallWindowLauncherController new];
        service.routingComponent.reportStore = [[MFSmallWindowReportStore alloc]
            initWithCurrentReportPath:MFSmallWindowProductionReportPath
                    historyReportPath:MFSmallWindowProductionReportHistoryPath
                  maximumCurrentBytes:512 * 1024
                  maximumHistoryBytes:2 * 1024 * 1024
                maximumHistoryEntries:8];
        // Keep the existing Service methods as a compatibility façade while
        // the Router owns the registry and root queues.
    });
    return service;
}

- (instancetype)initWorkerWithBundleIdentifier:(NSString *)bundleIdentifier
                                         router:(MFSmallWindowService *)router {
    self = [super init];
    if (self != nil) {
        _router = router;
        MFSmallWindowWorker *workerComponent = [[MFSmallWindowWorker alloc]
            initWithBundleIdentifier:bundleIdentifier
                              router:router.routerComponent];
        [workerComponent bindServiceFacade:self];
        // Register before the constructor returns so Router becomes the
        // canonical Worker owner. The façade/Worker pair is detached by
        // Router after cleanup, not during the current call stack.
        if (router.routerComponent != nil) {
            [router.routerComponent registerWorker:workerComponent];
        }
        _workerComponent = workerComponent;
        __weak MFSmallWindowService *weakSelf = self;
        _workerComponent.execution.reportEventHandler =
            ^(NSString *event,
              NSDictionary<NSString *, id> *details,
              BOOL terminal) {
            __strong MFSmallWindowService *strongSelf = weakSelf;
            [strongSelf recordReportEventDirect:event
                                         details:details
                                        terminal:terminal];
        };
        NSAssert(_workerComponent != nil,
                 @"Worker composition must establish a bundle context");
    }
    return self;
}

- (void)reconcileSwitcherVisualOcclusionForReason:(NSString *)reason
                                          occluded:(BOOL)occluded
                                             level:(CGFloat)level {
    NSAssert([NSThread isMainThread],
             @"Switcher visual occlusion must run on the main thread.");
    if (!self.routerMode) {
        return;
    }
    BOOL authorityResolved = NO;
    NSDictionary<NSString *, id> *authorityDetails = nil;
    BOOL authorityActive = MFSystemAppSwitcherIsActive(
        &authorityResolved, &authorityDetails);
    [[MFKeyboardCarrierController sharedController]
        setSystemSwitcherVisuallyOccluded:occluded
                                    reason:reason ?: @""];
    [self.routingComponent.launcherController setSystemSwitcherVisuallyOccluded:occluded
                                                        reason:reason ?: @""];
    NSUInteger presenterCount = 0;
    NSUInteger appliedCount = 0;
    NSMutableArray<NSDictionary<NSString *, id> *> *presenters =
        [NSMutableArray array];
    for (MFSmallWindowService *worker in
            [self.routingComponent.serviceFacadeWorkersSnapshot copy]) {
        MFSmallWindowShellPresenter *presenter = worker.context.presenter;
        if (presenter == nil) {
            continue;
        }
        presenterCount += 1;
        NSDictionary<NSString *, id> *before =
            [presenter diagnosticSnapshot];
        [presenter setSystemSwitcherVisuallyOccluded:occluded
                                              reason:reason ?: @"unspecified"];
        NSDictionary<NSString *, id> *after =
            [presenter diagnosticSnapshot];
        BOOL applied =
            [after[@"systemSwitcherVisuallyOccluded"] boolValue] ==
                occluded &&
            [after[@"systemSwitcherOcclusionApplied"] boolValue] ==
                occluded;
        if (applied) {
            appliedCount += 1;
        }
        if (presenters.count < 2) {
            [presenters addObject:@{
                @"bundleIdentifier": worker.context.bundleIdentifier ?: @"",
                @"presenterToken": MFSmallWindowObjectToken(presenter),
                @"presentationMode":
                    before[@"presentationMode"] ?: @"",
                @"beforeOverlayAlpha": before[@"overlayAlpha"] ?: @(-1),
                @"afterOverlayAlpha": after[@"overlayAlpha"] ?: @(-1),
                @"beforeOverlayInteraction":
                    before[@"overlayInteractionEnabled"] ?: @NO,
                @"afterOverlayInteraction":
                    after[@"overlayInteractionEnabled"] ?: @NO,
                @"shellFrameBefore": before[@"shellFrame"] ?: @"",
                @"shellFrameAfter": after[@"shellFrame"] ?: @"",
                @"miniTargetIdentityBefore":
                    before[@"miniSystemTargetIdentity"] ?: @"",
                @"miniTargetIdentityAfter":
                    after[@"miniSystemTargetIdentity"] ?: @"",
                @"miniTargetGenerationBefore":
                    before[@"miniSystemTargetGeneration"] ?: @0,
                @"miniTargetGenerationAfter":
                    after[@"miniSystemTargetGeneration"] ?: @0,
                @"applied": @(applied),
                @"inputContractSatisfied":
                    after[@"inputContractSatisfied"] ?: @NO
            }];
        }
    }
    NSLog(@"[MeiFlow] small-window switcher-visual-occlusion reason=%@ "
          "occluded=%d "
          "switcherWindow=%@ switcherWindowLevel=%.3f "
          "presenters=%lu applied=%lu details=%@",
          reason ?: @"",
          occluded,
          MFSmallWindowObjectToken(self.routingComponent.visibleSwitcherWindow),
          level,
          (unsigned long)presenterCount,
          (unsigned long)appliedCount,
          @{
              @"presenters": [presenters copy],
              @"startupPlaceholderCount": @0,
              @"authorityResolved": @(authorityResolved),
              @"authorityActive": @(authorityActive),
              @"authority": authorityDetails ?: @{}
          });
    [self reconcileCameraAccessScope];
    [self schedulePendingFloatingIntentDrain];
}

- (void)handleSystemAppSwitcherStateDidChangeNotification:
    (NSNotification *)notification {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf handleSystemAppSwitcherStateDidChangeNotification:
                notification];
        });
        return;
    }
    BOOL resolved = NO;
    NSDictionary<NSString *, id> *details = nil;
    BOOL semanticActive = MFSystemAppSwitcherIsActive(&resolved, &details);
    (void)semanticActive;
    BOOL exactApplicationKeyVisualEvidence =
        self.routingComponent.visibleSwitcherWindow != nil &&
        !self.routingComponent.visibleSwitcherWindow.hidden &&
        self.routingComponent.visibleSwitcherWindow.alpha > 0.01 &&
        self.routingComponent.visibleSwitcherWindow.isKeyWindow;
    // Window identity/key state is necessary but not sufficient: the same
    // retained SBMainSwitcherWindow becomes key during ordinary App launches.
    // Only a classified AppSwitcher destination may arm the visual gate.
    BOOL occluded = MFSmallWindowSwitcherVisualOcclusionAllowed(
        resolved, semanticActive, exactApplicationKeyVisualEvidence);
    self.routingComponent.switcherVisualOcclusionActive = occluded;
    CGFloat level = self.routingComponent.visibleSwitcherWindow == nil ? -1.0 :
        self.routingComponent.visibleSwitcherWindow.windowLevel;
    NSString *route = [details[@"route"] isKindOfClass:NSString.class] ?
        details[@"route"] : @"unknown";
    [self reconcileSwitcherVisualOcclusionForReason:
              [NSString stringWithFormat:
                  @"switcher-authority-%@", route]
                                             occluded:occluded
                                                level:level];
}

- (void)handleSwitcherWindowVisibilityNotification:
    (NSNotification *)notification {
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf handleSwitcherWindowVisibilityNotification:notification];
        });
        return;
    }
    UIWindow *window = [notification.object isKindOfClass:UIWindow.class] ?
        notification.object : nil;
    if ([notification.name isEqualToString:
            UIWindowDidBecomeHiddenNotification]) {
        Class coverSheetClass = NSClassFromString(@"SBCoverSheetWindow");
        if (window != nil && coverSheetClass != Nil &&
            [window isKindOfClass:coverSheetClass]) {
            MFSystemOverlayObserveCoverSheetHidden();
        }
    }
    // CoverSheet/Control Center and keyboard windows also deliver these
    // public visibility/key notifications. Recheck deferred actions later.
    [self schedulePendingFloatingIntentDrain];
    if (!MFSmallWindowIsMainSwitcherWindow(window)) {
        return;
    }
    // The transition observer remains the semantic authority used by gesture
    // policy. Exact application-key state is a separate, narrower visual-only
    // signal: it suppresses MeiFlow's overlay without publishing transition
    // state or changing Environment gesture classification.
    [[MFSceneTaskLifecycleBridge sharedBridge]
        ensureSwitcherDescriptionHookForTrigger:
            @"switcher-window-notification"];
    BOOL becameVisible = [notification.name isEqualToString:
        UIWindowDidBecomeVisibleNotification];
    BOOL becameKey = [notification.name isEqualToString:
        UIWindowDidBecomeKeyNotification];
    if (becameVisible || becameKey) {
        [[MFSceneTaskLifecycleBridge sharedBridge]
            refreshProtectedSessionSnapshotsForTrigger:
                (becameVisible ? @"switcher-window-became-visible" :
                                 @"switcher-window-became-key")];
        self.routingComponent.visibleSwitcherWindow = window;
        BOOL resolved = NO;
        NSDictionary<NSString *, id> *details = nil;
        BOOL semanticActive = MFSystemAppSwitcherIsActive(
            &resolved, &details);
        (void)semanticActive;
        BOOL exactApplicationKeyVisualEvidence =
            window.isKeyWindow && !window.hidden && window.alpha > 0.01;
        BOOL occluded = MFSmallWindowSwitcherVisualOcclusionAllowed(
            resolved, semanticActive, exactApplicationKeyVisualEvidence);
        self.routingComponent.switcherVisualOcclusionActive = occluded;
        NSString *visualReason = occluded ?
            @"switcher-window-semantic-app-switcher-and-application-key" :
            (exactApplicationKeyVisualEvidence ?
                @"switcher-window-key-non-switcher-transition-ignored" :
                @"switcher-window-visible-without-application-key");
        [self reconcileSwitcherVisualOcclusionForReason:visualReason
                                                 occluded:occluded
                                                     level:window.windowLevel];
        return;
    }
    BOOL resignedKey = [notification.name isEqualToString:
        UIWindowDidResignKeyNotification];
    if (resignedKey && self.routingComponent.visibleSwitcherWindow == window) {
        self.routingComponent.switcherVisualOcclusionActive = NO;
        [self reconcileSwitcherVisualOcclusionForReason:
                  @"switcher-window-resigned-application-key-visual-evidence"
                                                 occluded:NO
                                                     level:window.windowLevel];
        return;
    }
    if (![notification.name isEqualToString:
            UIWindowDidBecomeHiddenNotification] ||
        (self.routingComponent.visibleSwitcherWindow != nil &&
         self.routingComponent.visibleSwitcherWindow != window)) {
        return;
    }
    CGFloat priorLevel = window.windowLevel;
    self.routingComponent.visibleSwitcherWindow = nil;
    MFSystemAppSwitcherObserveSwitcherWindowHidden();
    BOOL resolved = NO;
    BOOL active = MFSystemAppSwitcherIsActive(&resolved, NULL);
    BOOL occluded = resolved && active;
    self.routingComponent.switcherVisualOcclusionActive = occluded;
    [self reconcileSwitcherVisualOcclusionForReason:
              @"switcher-window-hidden-negative-evidence"
                                             occluded:occluded
                                                 level:priorLevel];
}

// The shrink gesture samples in display space; poses live in the fixed space.
static void MFFullscreenShrinkFixedFingerSample(
    MFFullscreenShrinkGestureRecognizer *gesture,
    CGPoint *fingerOut,
    CGPoint *velocityOut
) {
    id<UICoordinateSpace> display = UIScreen.mainScreen.coordinateSpace;
    id<UICoordinateSpace> fixed = UIScreen.mainScreen.fixedCoordinateSpace;
    CGPoint finger = [display convertPoint:gesture.displayPoint toCoordinateSpace:fixed];
    CGPoint origin = [display convertPoint:CGPointZero toCoordinateSpace:fixed];
    CGPoint tip = [display convertPoint:gesture.displayVelocity toCoordinateSpace:fixed];
    if (fingerOut != NULL) *fingerOut = finger;
    if (velocityOut != NULL) *velocityOut = CGPointMake(tip.x - origin.x, tip.y - origin.y);
}

// Runs before the shrink intent cancels SpringBoard's Home gesture: freeze the
// system card where the finger holds it, so the whole Full -> floating motion
// is one continuous card (see MFFullscreenShrinkTakeover). Returns YES when
// SpringBoard's gesture should stay in flight until the live hand-over and
// then finish as its own Home animation (MFHomeGestureContinuation).
- (BOOL)beginFullscreenShrinkTakeoverForGesture:(MFFullscreenShrinkGestureRecognizer *)gesture {
    NSString *bundleIdentifier = gesture.latchedBundleIdentifier;
    if (!NSThread.isMainThread || bundleIdentifier.length == 0) return NO;
    id scene = nil;
    UIView *sourceView = [[MFSceneOwnerHandoffController sharedController]
        systemPresentationViewForBundleIdentifier:bundleIdentifier scene:&scene];
    MFSmallWindowInteractiveShrink *interaction = [MFSmallWindowInteractiveShrink new];
    interaction.bundleIdentifier = bundleIdentifier;
    CGPoint finger = CGPointZero, velocity = CGPointZero;
    MFFullscreenShrinkFixedFingerSample(gesture, &finger, &velocity);
    BOOL captured = sourceView != nil && [interaction captureSourceView:sourceView];
    BOOL grabbed = captured && [interaction beginGrabWithSourceView:sourceView
                                                   fixedFingerPoint:finger
                                                          fullWidth:sourceView.bounds.size.width];
    if (grabbed) [interaction updateGrabWithFixedFingerPoint:finger fixedVelocity:velocity];
    MFFullscreenShrinkTakeover *takeover = [MFFullscreenShrinkTakeover sharedTakeover];
    BOOL takeoverStarted = grabbed && [takeover beginWithInteraction:interaction sourceView:sourceView
                                                          recognizer:gesture intentSequence:gesture.intentSequence
                                                      miniAnchorLeft:gesture.targetSide == MFFullscreenShrinkTargetSideLeft];
    // SpringBoard may only finish Home while this exact Scene is protected:
    // the App stays foreground for the floating hand-over.
    NSString *sceneIdentifier = [MFContentLayoutObject(scene, @"identifier") isKindOfClass:NSString.class] ?
        MFContentLayoutObject(scene, @"identifier") : @"";
    // Without SpringBoard's gesture in flight the pipeline issues its own
    // Home request (requestExpectedBootstrapUnderlay); an armed continuation
    // would wait for a gesture end that never comes.
    BOOL continuesHome = takeoverStarted && takeover.systemGestureInFlight && sceneIdentifier.length > 0 &&
        [MFHomeGestureContinuation armForBundleIdentifier:bundleIdentifier];
    NSString *leaseToken = continuesHome ? [[MFSceneTaskLifecycleBridge sharedBridge]
        beginProtectingSceneObject:scene sceneIdentifier:sceneIdentifier
                            reason:@"fullscreen-shrink-home-continuation-v358"] : nil;
    if (continuesHome && leaseToken.length == 0) {
        [MFHomeGestureContinuation disarmWithReason:@"scene-protection-unavailable"];
        continuesHome = NO;
    }
    if (takeoverStarted) {
        __weak MFFullscreenShrinkGestureRecognizer *weakGesture = gesture;
        [takeover adoptSystemGestureWithRelease:^{
            [weakGesture acquireDeferredSystemGestureAssertion];
        } continuesHome:continuesHome ended:^{
            if (leaseToken.length > 0) {
                [[MFSceneTaskLifecycleBridge sharedBridge] stopProtectingSceneLeaseToken:leaseToken
                    reason:@"fullscreen-shrink-takeover-ended"];
            }
        }];
    }
    NSLog(@"[MeiFlow] fullscreen-shrink-takeover stage=intent-will-commit-v358 bundle=%@ sourceView=%d captured=%d grabbed=%d takeover=%d systemGestureInFlight=%d continuesHome=%d sceneProtected=%d captureFailure=%@",
          bundleIdentifier, sourceView != nil, captured, grabbed, takeoverStarted, takeover.systemGestureInFlight, continuesHome,
          leaseToken.length > 0, interaction.captureFailureReason ?: @"");
    return continuesHome;
}

- (void)start {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self start];
        });
        return;
    }
    if (self.routingComponent.started) {
        return;
    }
    self.routingComponent.started = YES;
    if (self.routerMode) {
        // One-time setup (replica window, Home-gesture hooks, LaunchServices
        // orientation records) must not land inside the first Full -> Mini.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [[MFFullscreenShrinkTakeover sharedTakeover] prewarm];
            for (NSString *bundle in @[MFSmallWindowWeChatBundleIdentifier, MFSmallWindowQQBundleIdentifier,
                                       MFSmallWindowDouyinBundleIdentifier]) {
                (void)MFSmallWindowInstalledOrientationPolicy(bundle, UIInterfaceOrientationPortrait);
            }
        });
    }
    NSNotificationCenter *notificationCenter =
        NSNotificationCenter.defaultCenter;
    [notificationCenter addObserver:self
                           selector:@selector(
                               handleSwitcherWindowVisibilityNotification:)
                               name:UIWindowDidBecomeVisibleNotification
                             object:nil];
    [notificationCenter addObserver:self
                           selector:@selector(
                               handleSwitcherWindowVisibilityNotification:)
                               name:UIWindowDidBecomeKeyNotification
                             object:nil];
    [notificationCenter addObserver:self
                           selector:@selector(
                               handleSwitcherWindowVisibilityNotification:)
                               name:UIWindowDidResignKeyNotification
                             object:nil];
    [notificationCenter addObserver:self
                           selector:@selector(
                               handleSwitcherWindowVisibilityNotification:)
                               name:UIWindowDidBecomeHiddenNotification
                             object:nil];
    [notificationCenter addObserver:self
                           selector:@selector(
                               handleSystemAppSwitcherStateDidChangeNotification:)
                               name:
                    MFSystemAppSwitcherActiveStateDidChangeNotification
                             object:nil];
    [notificationCenter addObserver:self
                           selector:@selector(
                               handleForegroundDisplayStateDidChangeNotification:)
                               name:
                    MFSceneStateDidChangeNotification
                             object:nil];
    MFSmallWindowSynchronizePreferences();
    [notificationCenter addObserver:self selector:@selector(handleAppDiagnosticPulse:) name:MFAppDiagnosticPulseDidReceiveNotification object:nil];
    [notificationCenter addObserver:self selector:@selector(handleForegroundDisplayStateDidChangeNotification:)
        name:MFContentLayoutDidChangeNotification object:nil];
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
    __weak typeof(self) weakSelf = self;
    // Development evidence: started with verbose diagnostics, or at the first
    // front-display change after they are switched on (431).
    MFSceneOrientationAuthorityProbe *orientationAuthorityProbe =
        [MFSceneOrientationAuthorityProbe sharedProbe];
    if (MFVerboseLoggingEnabled()) {
        [orientationAuthorityProbe start];
    }
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=workspace-orientation-clean-control-v180 activeWorkspaceEvidenceHooks=0 retainedOrientationTimeline=1 sceneLaunchProbeStarted=0 applicationContextBuilderStarted=0 layoutStateBuilderStarted=0 transactionFactoryStarted=0 appActivationTransactionStarted=0 launchPreparationStarted=0 workspaceCommitted=0 businessMutation=0");
    MFSceneTaskLifecycleBridge *taskBridge =
        [MFSceneTaskLifecycleBridge sharedBridge];
    taskBridge.frontDisplayDidChangeObserver = ^(id frontDisplay) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil) {
            return;
        }
        MFOpenTimelineMark(@"front-display");
        [self.routingComponent.launcherController refreshOrientationForReason:
            @"front-display-did-change"];
        MFOpenTimelineMark(@"front-display:launcher");
        NSString *frontmostBundleIdentifier = @"";
        MFFrontmostApplicationResolutionState frontmostState =
            MFResolveFrontmostApplication(
                &frontmostBundleIdentifier, NULL);
        if (MFVerboseLoggingEnabled()) {
            [orientationAuthorityProbe start];
            [orientationAuthorityProbe
                observeFrontDisplay:frontDisplay
                   bundleIdentifier:frontmostBundleIdentifier ?: @""
               frontmostApplication:
                    frontmostState ==
                        MFFrontmostApplicationResolutionStateApplication];
        }
        MFOpenTimelineMark(@"front-display:probe");
        if (!self.routingComponent.transitionInFlight &&
            frontmostState ==
                MFFrontmostApplicationResolutionStateApplication &&
            frontmostBundleIdentifier.length > 0 &&
            self.routingComponent.retainedBackgroundTasks[frontmostBundleIdentifier] != nil) {
            [self.routingComponent.retainedBackgroundTasks removeObjectForKey:
                frontmostBundleIdentifier];
            NSLog(@"[MeiFlow] small-window retained-task stage=invalidated reason=external-front-display bundle=%@",
                  frontmostBundleIdentifier);
        }
        [self reconcileWorkspaceFullRecordsForFrontmostBundleIdentifier:
                    frontmostBundleIdentifier
                                                   resolutionState:
                    frontmostState
                                                            reason:
                    @"front-display-owner-changed"];
        // 452: a small window opened beside a landscape App belongs to that
        // App's screen. Leaving the App for the home screen closes the window
        // with it instead of carrying it over as a portrait lightweight window
        // (user decision 2026-10-20). Decided before the per-worker reconcile,
        // which would already have left the landscape workspace for the
        // portrait home screen. The lock screen keeps the freeze/restore
        // contract and an in-flight router transition keeps its own close.
        BOOL leftToHome =
            frontmostState == MFFrontmostApplicationResolutionStateHome &&
            !self.routingComponent.transitionInFlight &&
            MFResolveSystemLockState(NULL) ==
                MFSystemLockStateResolutionUnlocked;
        for (MFSmallWindowService *worker in
                [self.routingComponent.serviceFacadeWorkersSnapshot copy]) {
            MFSmallWindowShellPresenter *presenter = worker.context.presenter;
            // The display is already portrait when the home screen reports
            // in, so the live flag is gone; the sticky marker remembers that
            // this attachment lived in the landscape workspace (452; 451
            // read only the live flag and never closed on device).
            BOOL landscapeWindow = presenter.landscapeWorkspaceActive ||
                presenter.landscapeWorkspaceEverActive;
            if (frontmostState == MFFrontmostApplicationResolutionStateHome &&
                worker.context.coordinator != nil) {
                [worker recordReportEvent:@"landscape-host-left-to-home-evaluated"
                                  details:@{
                    @"landscapeWorkspaceActive": @(presenter.landscapeWorkspaceActive),
                    @"landscapeWorkspaceEverActive": @(presenter.landscapeWorkspaceEverActive),
                    @"routerTransitionInFlight": @(self.routingComponent.transitionInFlight),
                    @"leftToHome": @(leftToHome),
                    @"closes": @(leftToHome && landscapeWindow)
                }
                                 terminal:NO];
            }
            if (leftToHome && worker.context.coordinator != nil &&
                landscapeWindow) {
                [worker recordReportEvent:@"landscape-host-left-to-home"
                                  details:@{
                    @"frontmostBundleIdentifier":
                        frontmostBundleIdentifier ?: @""
                }
                                 terminal:NO];
                [self requestCloseWorker:worker
                                  reason:@"landscape-host-left-to-home"];
                continue;
            }
            [worker handleFrontDisplayDidChange:frontDisplay];
        }
    };
    taskBridge.sceneDidDestroyObserver = ^(id sceneHandle, id scene) {
        __strong typeof(weakSelf) self = weakSelf;
        NSMutableArray<NSString *> *destroyedRetainedBundles =
            [NSMutableArray array];
        [self.routingComponent.retainedBackgroundTasks enumerateKeysAndObjectsUsingBlock:^(
            NSString *bundleIdentifier,
            id<MFHostedSceneSession> retainedSession,
            __unused BOOL *stop
        ) {
            id retainedScene =
                [retainedSession respondsToSelector:@selector(sceneObject)] ?
                    retainedSession.sceneObject : nil;
            id retainedHandle =
                [retainedSession respondsToSelector:@selector(sceneHandleObject)] ?
                    retainedSession.sceneHandleObject : nil;
            if (scene != nil && sceneHandle != nil &&
                retainedScene == scene && retainedHandle == sceneHandle) {
                [destroyedRetainedBundles addObject:bundleIdentifier];
            }
        }];
        [self.routingComponent.retainedBackgroundTasks removeObjectsForKeys:
            destroyedRetainedBundles];
        for (MFSmallWindowService *worker in
                [self.routingComponent.serviceFacadeWorkersSnapshot copy]) {
            [worker handleSceneHandle:sceneHandle didDestroyScene:scene];
        }
    };
    [taskBridge installLifecycleHooks];
    MFWorkspaceRouteObserver *routeObserver =
        [MFWorkspaceRouteObserver sharedObserver];
    routeObserver.observerBlock = ^(
        NSDictionary<NSString *, id> *observation
    ) {
        __strong typeof(weakSelf) self = weakSelf;
        NSString *routeTarget = [observation[@"targetBundleIdentifier"]
            isKindOfClass:NSString.class] ?
            observation[@"targetBundleIdentifier"] : @"";
        NSString *routeStage = [observation[@"stage"]
            isKindOfClass:NSString.class] ? observation[@"stage"] : @"";
        if (!self.routingComponent.transitionInFlight && routeTarget.length > 0 &&
            [routeStage isEqualToString:@"will-handle"] &&
            self.routingComponent.retainedBackgroundTasks[routeTarget] != nil) {
            [self.routingComponent.retainedBackgroundTasks removeObjectForKey:routeTarget];
            NSLog(@"[MeiFlow] small-window retained-task stage=invalidated reason=external-workspace-route bundle=%@",
                  routeTarget);
        }
        for (MFSmallWindowService *worker in
                [self.routingComponent.serviceFacadeWorkersSnapshot copy]) {
            [worker handleWorkspaceRouteObservation:observation];
        }
    };
    [routeObserver installHooks];
    MFSceneOwnerHandoffController *presenterOwnerObserver =
        [MFSceneOwnerHandoffController sharedController];
    presenterOwnerObserver.observerBlock = ^(
        NSDictionary<NSString *, id> *observation
    ) {
        __strong typeof(weakSelf) self = weakSelf;
        [self handleScenePresenterOwnerObservation:observation];
    };
    [presenterOwnerObserver installHook];
    NSLog(@"[MeiFlow] small-window presenter-owner-observer stage=installed diagnostics=%@",
          [presenterOwnerObserver diagnosticSnapshot]);
    self.routingComponent.launcherController.launchHandler = ^(
        NSString *bundleIdentifier,
        MFSmallWindowRequestSource source,
        MFSmallWindowLauncherMiniAnchorSide side,
        BOOL anchorSideValid
    ) {
        MFSmallWindowMiniAnchorSide contextSide =
            side == MFSmallWindowLauncherMiniAnchorSideLeft ?
                MFSmallWindowMiniAnchorSideLeft :
                MFSmallWindowMiniAnchorSideRight;
        [weakSelf routeLauncherSelectionBundleIdentifier:bundleIdentifier
                                               fromSource:source
                                           miniAnchorSide:contextSide
                                          anchorSideValid:anchorSideValid
                                                  attempt:0];
    };
    self.routingComponent.launcherController.appSelectionExpansionHandler = ^(BOOL expanded) {
        __strong typeof(weakSelf) self = weakSelf;
        for (MFSmallWindowService *worker in [self.routingComponent.serviceFacadeWorkersSnapshot copy]) {
            worker.context.presenter.launcherAppSelectionExpanded = expanded;
        }
    };
    self.routingComponent.launcherController.fullscreenShrinkIntentWillCommitHandler = ^BOOL(MFFullscreenShrinkGestureRecognizer *gesture) {
        return [weakSelf beginFullscreenShrinkTakeoverForGesture:gesture];
    };
    // Every touch of a latched, uncommitted candidate: the system card is
    // sampled so the commit continues its motion.
    self.routingComponent.launcherController.fullscreenShrinkCandidateSampleHandler = ^(MFFullscreenShrinkGestureRecognizer *gesture) {
        NSString *bundleIdentifier = gesture.latchedBundleIdentifier;
        if (bundleIdentifier.length == 0) return;
        UIView *sourceView = [[MFSceneOwnerHandoffController sharedController]
            systemPresentationViewForBundleIdentifier:bundleIdentifier scene:NULL];
        [[MFFullscreenShrinkTakeover sharedTakeover] sampleSourceCardView:sourceView];
    };
    self.routingComponent.launcherController.fullscreenShrinkProgressHandler = ^(MFFullscreenShrinkGestureRecognizer *gesture) {
        __strong typeof(weakSelf) self = weakSelf;
        BOOL sameIntent = self.routingComponent.lastFullscreenShrinkRecognizer == gesture &&
            self.routingComponent.lastFullscreenShrinkIntentSequence == gesture.intentSequence;
        if (!sameIntent && self.routingComponent.interactiveShrink != nil) {
            [self.routingComponent.interactiveShrink publishProgress:self.routingComponent.interactiveShrink.progress ended:NO cancelled:YES];
            self.routingComponent.interactiveShrink = nil;
        }
        BOOL begin = gesture.intentCommitted && gesture.latchedBundleIdentifier.length > 0 &&
            (gesture.state == UIGestureRecognizerStateBegan || gesture.state == UIGestureRecognizerStateChanged ||
             gesture.state == UIGestureRecognizerStateEnded) && self.routingComponent.interactiveShrink == nil && !sameIntent;
        if (begin) {
            // UIKit may coalesce Began/Ended in one input turn. The existing
            // root router owns environmental deferral; do not drop its intent here.
            self.routingComponent.lastFullscreenShrinkRecognizer = gesture;
            self.routingComponent.lastFullscreenShrinkIntentSequence = gesture.intentSequence;
            // The takeover already captured the system card for this intent.
            MFSmallWindowInteractiveShrink *interaction = [[MFFullscreenShrinkTakeover sharedTakeover]
                interactionForRecognizer:gesture intentSequence:gesture.intentSequence] ?:
                [MFSmallWindowInteractiveShrink new];
            interaction.bundleIdentifier = gesture.latchedBundleIdentifier;
            CGFloat travel = MAX(1.0, gesture.displayStartPoint.y -
                CGRectGetHeight(gesture.displayBounds) * 0.22);
            interaction.progress = MFSmallWindowInteractiveTrackingProgress(
                -gesture.displayTranslation.y, travel);
            interaction.releaseVelocity = -gesture.displayVelocity.y / travel;
            self.routingComponent.interactiveShrink = interaction;
            [self shrinkFullscreenBundleIdentifier:interaction.bundleIdentifier
                toMiniAnchorSide:gesture.targetSide == MFFullscreenShrinkTargetSideLeft
                    ? MFSmallWindowMiniAnchorSideLeft : MFSmallWindowMiniAnchorSideRight];
        }
        MFSmallWindowInteractiveShrink *interaction = self.routingComponent.interactiveShrink;
        if (![interaction.bundleIdentifier isEqualToString:gesture.latchedBundleIdentifier]) return;
        CGFloat travel = MAX(1.0, gesture.displayStartPoint.y -
            CGRectGetHeight(gesture.displayBounds) * 0.22);
        CGFloat interactiveProgress = MFSmallWindowInteractiveTrackingProgress(
            -gesture.displayTranslation.y,
            travel);
        interaction.releaseVelocity = -gesture.displayVelocity.y / travel;
        BOOL ended = gesture.state == UIGestureRecognizerStateEnded;
        BOOL cancelled = gesture.state == UIGestureRecognizerStateCancelled ||
            gesture.state == UIGestureRecognizerStateFailed;
        if (interaction.grabActive) {
            CGPoint finger = CGPointZero, velocity = CGPointZero;
            MFFullscreenShrinkFixedFingerSample(gesture, &finger, &velocity);
            [interaction updateGrabWithFixedFingerPoint:finger fixedVelocity:velocity];
            if (ended || cancelled) {
                [interaction releaseGrabWithFixedVelocity:velocity];
                MFOpenTimelineMark(@"live-release");
            }
            MFVerboseLog(@"[MeiFlow] shrink-trace stage=touch t=%.3f state=%ld finger=(%.1f,%.1f) v=(%.0f,%.0f) travel=%.1f",
                  CACurrentMediaTime(), (long)gesture.state, finger.x, finger.y, velocity.x, velocity.y,
                  -gesture.displayTranslation.y);
            [[MFFullscreenShrinkTakeover sharedTakeover] refreshReplica];
        }
        [interaction publishProgress:interactiveProgress
            ended:ended
            cancelled:cancelled];
        if (interaction.ended || interaction.cancelled) self.routingComponent.interactiveShrink = nil;
    };
    self.routingComponent.launcherController.interactionEventHandler = ^(
        NSString *event,
        NSDictionary<NSString *, id> *details
    ) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || event.length == 0) {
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
    };
    BOOL foundVisibleSwitcherWindow = NO;
    for (UIWindow *window in MFMainSpringBoardWindowScene().windows ?: @[]) {
        if (!MFSmallWindowIsMainSwitcherWindow(window) || window.hidden ||
            window.alpha <= 0.01) {
            continue;
        }
        foundVisibleSwitcherWindow = YES;
        [self handleSwitcherWindowVisibilityNotification:
            [NSNotification notificationWithName:
                UIWindowDidBecomeVisibleNotification
                                        object:window]];
        break;
    }
    if (!foundVisibleSwitcherWindow) {
        MFSystemAppSwitcherObserveSwitcherWindowHidden();
    }
    [self.routingComponent.launcherController start];

    CFNotificationCenterRef center = CFNotificationCenterGetDarwinNotifyCenter();
    if (MFSmallWindowLockStateNotifyToken < 0) {
        int token = -1;
        MFSmallWindowLockStateRegistrationStatus = notify_register_check(
            "com.apple.springboard.lockstate", &token);
        if (MFSmallWindowLockStateRegistrationStatus == NOTIFY_STATUS_OK) {
            MFSmallWindowLockStateNotifyToken = token;
        }
        NSLog(@"[MeiFlow] small-window lock-state stage=registered registrationStatus=%u tokenAvailable=%d stateSemanticsApplied=0 behaviorMutated=0",
              MFSmallWindowLockStateRegistrationStatus,
              MFSmallWindowLockStateNotifyToken >= 0);
    }
    CFNotificationCenterAddObserver(center,
                                    NULL,
                                    MFSmallWindowServicePreferencesCallback,
                                    MFSmallWindowPreferencesChangedNotification,
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(center,
                                    NULL,
                                    MFSmallWindowServiceLockStateCallback,
                                    MFSmallWindowLockStateNotification,
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    NSLog(@"[MeiFlow] small-window service stage=started fullscreenContract=%@",
          MFSystemWorkspaceOpenContractAvailable() ? @"available" : @"unavailable");
    if (self.routerMode) {
        // A floating window writes its landscape position back when it
        // closes, minimizes or hides; the Settings reset waits for none.
        __weak typeof(self) weakRoot = self;
        [[MFLandscapeHorizontalResetRequest sharedRequest] startWithFloatingActive:^BOOL{
            __strong typeof(weakRoot) root = weakRoot;
            MFSmallWindowSessionRegistry *registry = root.routingComponent.sessionRegistry;
            return root == nil || root.routingComponent.transitionInFlight || registry.interactiveRecord != nil ||
                registry.miniRecord != nil || registry.edgeHiddenRecord != nil;
        }];
    }
    [self persistRootActiveSessionIndex];
}

// 453: the shell left the landscape workspace because the display turned
// portrait. If the frontmost is already the home screen or another App, the
// landscape host was left and the window closes now, about a second before
// the front-display event that 452 waited for; the game rotating itself keeps
// the window. The front-display observer stays as the fallback.
- (void)handleLandscapeWorkspaceExitForReason:(NSString *)reason {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleLandscapeWorkspaceExitForReason:reason];
        });
        return;
    }
    MFSmallWindowService *router = self.router;
    if (router == nil || self.context == nil ||
        self.context.coordinator == nil) {
        return;
    }
    NSString *frontmostBundleIdentifier = @"";
    MFFrontmostApplicationResolutionState frontmostState =
        MFResolveFrontmostApplication(&frontmostBundleIdentifier, NULL);
    frontmostBundleIdentifier = frontmostBundleIdentifier ?: @"";
    NSString *hostBundleIdentifier =
        self.context.bootstrapUnderlayBundleIdentifier ?: @"";
    NSString *ownBundleIdentifier = self.context.bundleIdentifier ?: @"";
    BOOL unlocked = MFResolveSystemLockState(NULL) ==
        MFSystemLockStateResolutionUnlocked;
    BOOL hostLeft =
        frontmostState == MFFrontmostApplicationResolutionStateHome ||
        (frontmostState == MFFrontmostApplicationResolutionStateApplication &&
         frontmostBundleIdentifier.length > 0 &&
         ![frontmostBundleIdentifier isEqualToString:hostBundleIdentifier] &&
         ![frontmostBundleIdentifier isEqualToString:ownBundleIdentifier]);
    BOOL closes = hostLeft && unlocked && !router.routingComponent.transitionInFlight;
    [self recordReportEvent:@"landscape-workspace-exited"
                    details:@{
        @"reason": reason ?: @"",
        @"frontmostState": @(frontmostState),
        @"frontmostBundleIdentifier": frontmostBundleIdentifier,
        @"hostBundleIdentifier": hostBundleIdentifier,
        @"unlocked": @(unlocked),
        @"routerTransitionInFlight": @(router.routingComponent.transitionInFlight),
        @"closes": @(closes)
    }
                   terminal:NO];
    if (closes) {
        [router requestCloseWorker:self
                            reason:@"landscape-host-left-to-home"];
    }
}

- (void)handleFrontDisplayDidChange:(id)frontDisplay {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleFrontDisplayDidChange:frontDisplay];
        });
        return;
    }
    [self.context.presenter reconcileDisplayWorkspaceForReason:
        @"front-display-event-v129"];
    if (self.context.activeReport == nil) {
        return;
    }
    NSString *frontmostBundleIdentifier =
        MFFrontmostApplicationBundleIdentifier();
    NSString *activeTarget =
        self.context.coordinator.activeRequest.bundleIdentifier ?:
            self.context.bundleIdentifier;
    BOOL bootstrapCompetingApplicationOwner =
        self.context.activeOpenUsesBootstrapHandoff &&
        self.context.bootstrapUnderlayKind !=
            MFSmallWindowBootstrapUnderlayKindUnresolved &&
        frontmostBundleIdentifier.length > 0 &&
        ![frontmostBundleIdentifier isEqualToString:activeTarget] &&
        (self.context.bootstrapUnderlayKind ==
                MFSmallWindowBootstrapUnderlayKindHome ||
         ![frontmostBundleIdentifier isEqualToString:
            self.context.bootstrapUnderlayBundleIdentifier]);
    if (bootstrapCompetingApplicationOwner &&
        !self.context.bootstrapUnderlayCompetingOwnerObserved) {
        self.context.bootstrapUnderlayCompetingOwnerObserved = YES;
        self.context.bootstrapUnderlayCompetingOwnerBundleIdentifier =
            frontmostBundleIdentifier;
        NSDictionary<NSString *, id> *competingOwnerDetails = @{
            @"frontmostBundleIdentifier": frontmostBundleIdentifier,
            @"targetBundleIdentifier": activeTarget ?: @"",
            @"expectedUnderlay": [self bootstrapUnderlaySnapshot],
            @"sticky": @YES
        };
        [self recordReportEvent:
            @"bootstrap-underlay-competing-owner-observed-v186"
                        details:competingOwnerDetails
                       terminal:NO];
        [self abortBootstrapUnderlayForBundleIdentifier:activeTarget
                                                 reason:
            @"bootstrap-underlay-competing-owner-observed-v186"
                                                details:
            competingOwnerDetails];
        return;
    }
    BOOL workspaceReacquiredDuringFloatingOpen =
        MFSmallWindowOpenRouteShouldAbortForTargetWorkspaceReacquisition(
            self.context.activeOpenRoute,
            self.context.surfaceLease.transferPhase ==
                MFSmallWindowSurfaceTransferPhaseSourceReleased) &&
        self.context.activeOpenUsesExactExistingScene &&
        self.context.openTransaction.state ==
            MFSmallWindowOpenTransactionStateWaitingSurface &&
        activeTarget.length > 0 &&
        [frontmostBundleIdentifier isEqualToString:activeTarget];
    if (workspaceReacquiredDuringFloatingOpen) {
        self.context.workspaceRouteReacquiredDuringFloatingOpen = YES;
    }
    if (self.context.activeWorkspaceHandoff == nil && activeTarget.length > 0 &&
        ![frontmostBundleIdentifier isEqualToString:activeTarget]) {
        self.context.activeRequestWorkspaceSourceBundleIdentifier =
            frontmostBundleIdentifier ?: @"";
    }
    BOOL matchedActiveHandoff = self.context.activeWorkspaceHandoff != nil &&
        [self.context.activeWorkspaceHandoff
            observeFrontmostBundleIdentifier:frontmostBundleIdentifier];
    [self recordReportEvent:@"front-display-did-change-observed"
                    details:@{
        @"frontDisplayClass": frontDisplay == nil ? @"" :
            NSStringFromClass([frontDisplay class]),
        @"frontDisplayToken": MFSmallWindowObjectToken(frontDisplay),
        @"frontmostBundleIdentifier": frontmostBundleIdentifier ?: @"",
        @"capturedWorkspaceUnderlayBundleIdentifier":
            self.context.activeRequestWorkspaceSourceBundleIdentifier ?: @"",
        @"matchedActiveHandoff": @(matchedActiveHandoff),
        @"workspaceReacquiredDuringFloatingOpen": @(
            workspaceReacquiredDuringFloatingOpen),
        @"observerOnly": @YES,
        @"switcherStateInferred": @NO,
        @"taskBridge": [[MFSceneTaskLifecycleBridge sharedBridge]
            diagnosticSnapshot]
    }
                   terminal:NO];
}

- (void)reconcileContentLayoutForWorker:(MFSmallWindowService *)worker state:(NSDictionary *)state {
    MFSmallWindowSessionContext *context=worker.context;
    if(!context||context.sceneDestructionInvalidated||[self.routingComponent serviceFacadeForBundleIdentifier:context.bundleIdentifier]!=worker||context.presenter.liveDismissalStarted)return;
    if(state&&![state[@"bundleIdentifier"]isEqual:context.bundleIdentifier])return;
    id<MFHostedSceneSession> session=context.coordinator.activeSession;
    id scene=[session respondsToSelector:@selector(sceneObject)]?session.sceneObject:context.expectedDemotionScene;
    NSString *sceneID=MFContentLayoutObject(scene,@"identifier");NSInteger pid=MFContentLayoutScenePID(scene);
    if(![sceneID isKindOfClass:NSString.class]||sceneID.length==0||pid<=0)return;
    if(!state)state=[MFSceneStateBridge contentLayoutStateForBundle:context.bundleIdentifier scene:sceneID pid:pid];
    NSDictionary *layout=state[@"contentLayout"];
    if(!layout||![state[@"active"]boolValue]||![state[@"bundleIdentifier"]isEqual:context.bundleIdentifier]||
       ![state[@"sceneIdentifier"]isEqual:sceneID]||[layout[@"sourcePID"]integerValue]!=pid)return;
    uint64_t generation=[state[@"geometryGeneration"]unsignedLongLongValue];
    if(context.contentLayoutPID==pid&&generation<=context.contentLayoutGeneration)return;
    context.contentLayoutPID=pid;context.contentLayoutGeneration=generation;
    NSLog(@"[MeiFlow] content-layout-owned bundle=%@ scene=%@ pid=%ld generation=%llu",context.bundleIdentifier,sceneID,(long)pid,(unsigned long long)generation);
    [context.presenter queueContentLayout:layout];
}

- (void)handleForegroundDisplayStateDidChangeNotification:
        (NSNotification *)notification {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleForegroundDisplayStateDidChangeNotification:
                notification];
        });
        return;
    }
    if (!self.routerMode ||
        (![notification.name isEqualToString:MFSceneStateDidChangeNotification] &&
         ![notification.name isEqualToString:MFContentLayoutDidChangeNotification])) {
        return;
    }
    MFOpenTimelineMark([notification.name isEqual:MFContentLayoutDidChangeNotification] ?
        @"content-layout-change" : @"foreground-bridge");
    for (MFSmallWindowService *worker in
            [self.routingComponent.serviceFacadeWorkersSnapshot copy]) {
        if([notification.name isEqual:MFContentLayoutDidChangeNotification]) {
            [self reconcileContentLayoutForWorker:worker state:notification.userInfo];
            MFOpenTimelineMark(@"content-layout-reconciled");
            continue;
        }
        [worker.context.presenter reconcileDisplayWorkspaceForReason:
            @"foreground-bridge-state-v129"];
        MFOpenTimelineMark(@"foreground-bridge:reconciled");
        MFSmallWindowCoordinator *coordinator =
            worker.context.coordinator;
        if (coordinator != nil && coordinator.activeSession != nil &&
            worker.context.surfaceReadinessStartedAt != nil &&
            !worker.context.activeHostRevealed) {
            [worker scheduleSurfaceReadinessForCoordinator:coordinator
                                          bundleIdentifier:
                worker.context.bundleIdentifier
                                                generation:
                worker.context.surfaceReadinessGeneration
                                                     delay:0.0];
        }
    }
}

- (void)handleSceneHandle:(id)sceneHandle didDestroyScene:(id)scene {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleSceneHandle:sceneHandle didDestroyScene:scene];
        });
        return;
    }
    id<MFHostedSceneSession> activeSession =
        self.context.coordinator.activeSession ?:
        self.context.workspaceFullRetainedSession ?:
        self.routingComponent.retainedBackgroundTasks[self.context.bundleIdentifier];
    id expectedHandle =
        [activeSession respondsToSelector:@selector(sceneHandleObject)] ?
            activeSession.sceneHandleObject : nil;
    id expectedScene =
        [activeSession respondsToSelector:@selector(sceneObject)] ?
            activeSession.sceneObject : nil;
    BOOL matchesActiveHandle = expectedHandle != nil &&
        sceneHandle != nil && expectedHandle == sceneHandle;
    BOOL matchesActiveScene = expectedScene != nil && scene != nil &&
        expectedScene == scene;
    MFSmallWindowSessionRecord *record =
        [self.router.routingComponent.sessionRegistry recordForBundleIdentifier:
            self.context.bundleIdentifier];
    NSString *destroyedHandleToken = MFSmallWindowObjectToken(sceneHandle);
    NSString *destroyedSceneToken = MFSmallWindowObjectToken(scene);
    BOOL matchesRetainedHandle = record.handleToken.length > 0 &&
        [record.handleToken isEqualToString:destroyedHandleToken];
    BOOL matchesRetainedScene = record.sceneToken.length > 0 &&
        [record.sceneToken isEqualToString:destroyedSceneToken];
    NSString *expectedProcessToken =
        MFSmallWindowSessionProcessToken(activeSession);
    BOOL processIdentityStable = record.processToken.length > 0 &&
        expectedProcessToken.length > 0 &&
        [record.processToken isEqualToString:expectedProcessToken];
    BOOL exactObjectPairDestroyed = matchesActiveHandle &&
        matchesActiveScene;
    BOOL exactTokenPairDestroyed = matchesRetainedHandle &&
        matchesRetainedScene;
    // The hook reports the exact handle receiver and destroyed Scene object
    // as one pair.  That pair is authoritative even if original teardown has
    // already cleared scene.clientProcess before our observer runs.
    BOOL exactSessionDestroyed = exactObjectPairDestroyed ||
        exactTokenPairDestroyed;
    if (self.context.activeReport != nil) {
        [self recordReportEvent:@"scene-did-destroy-observed"
                        details:@{
            @"sceneHandleClass": sceneHandle == nil ? @"" :
                NSStringFromClass([sceneHandle class]),
            @"sceneHandleToken": MFSmallWindowObjectToken(sceneHandle),
            @"sceneClass": scene == nil ? @"" :
                NSStringFromClass([scene class]),
            @"sceneToken": MFSmallWindowObjectToken(scene),
            @"expectedHandleToken": MFSmallWindowObjectToken(expectedHandle),
            @"expectedSceneToken": MFSmallWindowObjectToken(expectedScene),
            @"matchesActiveHandle": @(matchesActiveHandle),
            @"matchesActiveScene": @(matchesActiveScene),
            @"matchesRetainedHandle": @(matchesRetainedHandle),
            @"matchesRetainedScene": @(matchesRetainedScene),
            @"expectedProcessToken": expectedProcessToken ?: @"",
            @"recordProcessToken": record.processToken ?: @"",
            @"processIdentityStable": @(processIdentityStable),
            @"exactObjectPairDestroyed": @(exactObjectPairDestroyed),
            @"exactTokenPairDestroyed": @(exactTokenPairDestroyed),
            @"observerOnly": @(!exactSessionDestroyed),
            @"shellMutationIssued": @(exactSessionDestroyed),
            @"taskBridge": [[MFSceneTaskLifecycleBridge sharedBridge]
                diagnosticSnapshot]
        }
                       terminal:NO];
    }
    if (exactSessionDestroyed) {
        [self.router invalidateWorkerForDestroyedScene:self
                                           sceneHandle:sceneHandle
                                                 scene:scene];
    }
}

- (void)handleWorkspaceRouteObservation:
        (NSDictionary<NSString *, id> *)observation {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleWorkspaceRouteObservation:observation];
        });
        return;
    }
    if (![observation isKindOfClass:NSDictionary.class]) {
        return;
    }
    MFWorkspaceHandoffTransaction *transaction =
        self.context.activeWorkspaceHandoff;
    BOOL matchedActiveHandoff = transaction != nil &&
        [transaction observeWorkspaceRoute:observation];
    NSString *routeTarget = [observation[@"targetBundleIdentifier"]
        isKindOfClass:NSString.class] ?
        observation[@"targetBundleIdentifier"] : @"";
    NSString *routeStage = [observation[@"stage"]
        isKindOfClass:NSString.class] ? observation[@"stage"] : @"";
    NSString *activeFloatingTarget =
        self.context.coordinator.activeRequest.bundleIdentifier ?: @"";
    BOOL workspaceReacquiredDuringFloatingOpen =
        MFSmallWindowOpenRouteShouldAbortForTargetWorkspaceReacquisition(
            self.context.activeOpenRoute,
            self.context.surfaceLease.transferPhase ==
                MFSmallWindowSurfaceTransferPhaseSourceReleased) &&
        self.context.activeOpenUsesExactExistingScene &&
        self.context.openTransaction.state ==
            MFSmallWindowOpenTransactionStateWaitingSurface &&
        activeFloatingTarget.length > 0 &&
        [routeTarget isEqualToString:activeFloatingTarget] &&
        [routeStage isEqualToString:@"will-handle"];
    if (workspaceReacquiredDuringFloatingOpen) {
        self.context.workspaceRouteReacquiredDuringFloatingOpen = YES;
    }
    if (self.context.activeReport != nil) {
        [self recordReportEvent:@"workspace-open-route-observed"
                        details:@{
            @"route": observation,
            @"matchedActiveHandoff": @(matchedActiveHandoff),
            @"workspaceReacquiredDuringFloatingOpen": @(
                workspaceReacquiredDuringFloatingOpen),
            @"methodReturnIsCompletion": @NO,
            @"handoff": transaction == nil ? @{} :
                [transaction diagnosticSnapshot]
        }
                       terminal:NO];
    }
}
