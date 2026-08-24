- (NSDictionary<NSString *, id> *)crossAspectWorkspaceEvidenceForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                                   aspect:
        (MFSmallWindowOrientationAspect)aspect {
    NSInteger orientationValue = UIInterfaceOrientationUnknown;
    BOOL orientationResolved = MFResolveMainDisplayInterfaceOrientation(
        &orientationValue, NULL);
    UIInterfaceOrientation orientation =
        (UIInterfaceOrientation)orientationValue;
    MFSmallWindowOrientationAspect orientationAspect =
        orientationResolved && UIInterfaceOrientationIsLandscape(orientation) ?
            MFSmallWindowOrientationAspectLandscape :
        (orientationResolved && UIInterfaceOrientationIsPortrait(orientation) ?
            MFSmallWindowOrientationAspectPortrait :
            MFSmallWindowOrientationAspectUnresolved);
    CGRect displayBounds = UIScreen.mainScreen.coordinateSpace.bounds;
    BOOL displayMatches = MFSmallWindowOrientationAspectMatchesSize(
        aspect,
        (MFSmallWindowOrientationSize){
            displayBounds.size.width, displayBounds.size.height});

    NSString *frontmostBundleIdentifier = @"";
    NSDictionary<NSString *, id> *frontmostDetails = nil;
    MFFrontmostApplicationResolutionState frontmostState =
        MFResolveFrontmostApplication(
            &frontmostBundleIdentifier, &frontmostDetails);
    BOOL frontmostMatches = frontmostState ==
            MFFrontmostApplicationResolutionStateApplication &&
        [frontmostBundleIdentifier isEqualToString:bundleIdentifier];

    NSDictionary<NSString *, id> *bridge =
        [MFBridgeTransport latestForegroundStateDictionary] ?: @{};
    NSDate *bridgeReceivedAt = [bridge[@"receivedAt"]
        isKindOfClass:NSDate.class] ? bridge[@"receivedAt"] : nil;
    NSTimeInterval bridgeAge = bridgeReceivedAt == nil ? INFINITY :
        -[bridgeReceivedAt timeIntervalSinceNow];
    BOOL bridgeFresh = isfinite(bridgeAge) && bridgeAge >= 0.0 &&
        bridgeAge <= 2.5;
    BOOL bridgeMatches = bridgeFresh && [bridge[@"active"] boolValue] &&
        [bridge[@"bundleIdentifier"] isEqualToString:bundleIdentifier] &&
        MFSmallWindowOrientationAspectMatchesSize(
            aspect,
            (MFSmallWindowOrientationSize){
                [bridge[@"width"] doubleValue],
                [bridge[@"height"] doubleValue]}) &&
        ((aspect == MFSmallWindowOrientationAspectLandscape &&
          UIInterfaceOrientationIsLandscape(
              (UIInterfaceOrientation)[bridge[@"interfaceOrientation"]
                  integerValue])) ||
         (aspect == MFSmallWindowOrientationAspectPortrait &&
          UIInterfaceOrientationIsPortrait(
              (UIInterfaceOrientation)[bridge[@"interfaceOrientation"]
                  integerValue])));

    id scene = nil;
    id handle = nil;
    id clientProcess = nil;
    NSDictionary<NSString *, id> *identity = nil;
    BOOL identityComplete = MFResolveUniqueApplicationSceneIdentity(
        bundleIdentifier,
        &scene,
        &handle,
        &clientProcess,
        &identity);
    identity = identity ?: @{};
    NSDictionary<NSString *, id> *lifecycle =
        MFApplicationSceneLifecycleSnapshot(scene) ?: @{};
    NSString *sceneIdentifier = [identity[@"sceneIdentifier"]
        isKindOfClass:NSString.class] ? identity[@"sceneIdentifier"] : @"";
    BOOL bridgeSceneMatches = sceneIdentifier.length > 0 &&
        [bridge[@"sceneIdentifier"] isEqualToString:sceneIdentifier];
    BOOL lifecycleReady = [lifecycle[@"evidenceComplete"] boolValue] &&
        [lifecycle[@"foreground"] boolValue] &&
        ![lifecycle[@"backgrounded"] boolValue] &&
        [lifecycle[@"contentState"] integerValue] == 2;
    BOOL ready = aspect != MFSmallWindowOrientationAspectUnresolved &&
        orientationAspect == aspect && displayMatches && frontmostMatches &&
        bridgeMatches && bridgeSceneMatches && identityComplete &&
        lifecycleReady && scene != nil && handle != nil &&
        clientProcess != nil;
    return @{
        @"ready": @(ready),
        @"bundleIdentifier": bundleIdentifier ?: @"",
        @"requiredAspect": @(aspect),
        @"orientationResolved": @(orientationResolved),
        @"orientation": @(orientationValue),
        @"orientationAspect": @(orientationAspect),
        @"displayBounds": NSStringFromCGRect(displayBounds),
        @"displayMatches": @(displayMatches),
        @"frontmostState":
            MFFrontmostApplicationResolutionStateName(frontmostState),
        @"frontmostBundleIdentifier": frontmostBundleIdentifier ?: @"",
        @"frontmostMatches": @(frontmostMatches),
        @"frontmostDetails": frontmostDetails ?: @{},
        @"bridgeFresh": @(bridgeFresh),
        @"bridgeAge": isfinite(bridgeAge) ? @(bridgeAge) : @(-1),
        @"bridgeMatches": @(bridgeMatches),
        @"bridgeSceneMatches": @(bridgeSceneMatches),
        @"bridgeBundleIdentifier": bridge[@"bundleIdentifier"] ?: @"",
        @"bridgeSceneIdentifier": bridge[@"sceneIdentifier"] ?: @"",
        @"identityComplete": @(identityComplete),
        @"lifecycleReady": @(lifecycleReady),
        @"sceneIdentifier": sceneIdentifier,
        @"sceneToken": MFSmallWindowObjectToken(scene),
        @"handleToken": MFSmallWindowObjectToken(handle),
        @"processToken": MFSmallWindowObjectToken(clientProcess)
    };
}

- (BOOL)beginCrossAspectBootstrapIfNeededForBundleIdentifier:
            (NSString *)bundleIdentifier
                                                   fromSource:
            (MFSmallWindowRequestSource)source
                                                frontmostState:
            (MFFrontmostApplicationResolutionState)frontmostState
                                   frontmostBundleIdentifier:
            (NSString *)frontmostBundleIdentifier
                                            frontmostIsTarget:(BOOL)frontmostIsTarget {
    MFSmallWindowCrossAspectBootstrapTransaction *existing =
        self.context.activeCrossAspectBootstrap;
    if (existing != nil) {
        return existing.stage ==
            MFSmallWindowCrossAspectBootstrapStageWaitingTargetWorkspace;
    }
    if (frontmostIsTarget || bundleIdentifier.length == 0) {
        return NO;
    }

    NSInteger orientationValue = UIInterfaceOrientationUnknown;
    BOOL orientationResolved = MFResolveMainDisplayInterfaceOrientation(
        &orientationValue, NULL);
    UIInterfaceOrientation orientation =
        (UIInterfaceOrientation)orientationValue;
    MFSmallWindowOrientationAspect currentAspect =
        orientationResolved && UIInterfaceOrientationIsLandscape(orientation) ?
            MFSmallWindowOrientationAspectLandscape :
        (orientationResolved && UIInterfaceOrientationIsPortrait(orientation) ?
            MFSmallWindowOrientationAspectPortrait :
            MFSmallWindowOrientationAspectUnresolved);
    NSDictionary<NSString *, id> *policy =
        MFSmallWindowInstalledOrientationPolicy(
            bundleIdentifier, orientationValue);
    MFSmallWindowOrientationAspect targetAspect =
        (MFSmallWindowOrientationAspect)[policy[@"aspectValue"] integerValue];
    BOOL targetConstrained = [policy[@"constrained"] boolValue] &&
        targetAspect != MFSmallWindowOrientationAspectUnresolved;
    CGRect displayBounds = UIScreen.mainScreen.coordinateSpace.bounds;
    BOOL currentDisplayStable = orientationResolved &&
        currentAspect != MFSmallWindowOrientationAspectUnresolved &&
        MFSmallWindowOrientationAspectMatchesSize(
            currentAspect,
            (MFSmallWindowOrientationSize){
                displayBounds.size.width, displayBounds.size.height});
    if (!targetConstrained || targetAspect == currentAspect) {
        return NO;
    }
    if (!currentDisplayStable || !MFSystemWorkspaceOpenContractAvailable()) {
        self.context.ownerResolutionInFlight = NO;
        [self recordReportEvent:@"cross-aspect-bootstrap-admission-rejected-v126"
                        details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"source": MFSmallWindowRequestSourceName(source),
            @"orientationResolved": @(orientationResolved),
            @"currentAspect": @(currentAspect),
            @"targetAspect": @(targetAspect),
            @"displayBounds": NSStringFromCGRect(displayBounds),
            @"workspaceContract": @(MFSystemWorkspaceOpenContractAvailable()),
            @"clientSurfaceRotationApplied": @NO
        }
                       terminal:YES];
        return YES;
    }

    NSString *sourceUnderlay = frontmostState ==
            MFFrontmostApplicationResolutionStateApplication ?
        frontmostBundleIdentifier ?: @"" : @"";
    self.context.crossAspectBootstrapGeneration += 1;
    self.context.crossAspectBootstrapRequestSource = source;
    NSUInteger generation = self.context.crossAspectBootstrapGeneration;
    MFSmallWindowCrossAspectBootstrapTransaction *transaction =
        [[MFSmallWindowCrossAspectBootstrapTransaction alloc]
            initWithGeneration:generation
                  targetBundleIdentifier:bundleIdentifier
           sourceUnderlayBundleIdentifier:sourceUnderlay
                             targetAspect:targetAspect
                             sourceAspect:currentAspect];
    self.context.activeCrossAspectBootstrap = transaction;
    [transaction markTargetOpenRequestIssued];
    [self recordReportEvent:@"cross-aspect-bootstrap-started-v126"
                    details:@{
        @"transaction": [transaction diagnosticSnapshot],
        @"orientationPolicy": policy ?: @{},
        @"displayBounds": NSStringFromCGRect(displayBounds),
        @"execution": @"system-target-workspace-then-exact-scene-demotion",
        @"fixedDelayUsed": @NO,
        @"clientSurfaceRotationApplied": @NO
    }
                   terminal:NO];

    __weak typeof(self) weakSelf = self;
    dispatch_async(self.context.workspaceOpenQueue, ^{
        @autoreleasepool {
            __block BOOL reportedSuccess = NO;
            __block NSException *openException = nil;
            @try {
                reportedSuccess = MFOpenApplicationWithSystemWorkspace(
                    bundleIdentifier);
            } @catch (NSException *exception) {
                openException = exception;
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (self == nil ||
                    self.context.activeCrossAspectBootstrap != transaction ||
                    transaction.generation != generation) {
                    return;
                }
                [transaction markTargetOpenMethodReturned:reportedSuccess
                                            exceptionName:openException.name];
                [self recordReportEvent:
                    @"cross-aspect-bootstrap-target-open-returned-v126"
                                details:@{
                    @"transaction": [transaction diagnosticSnapshot],
                    @"methodReturnIsCompletion": @NO,
                    @"exceptionReason": openException.reason ?: @""
                }
                               terminal:NO];
            });
        }
    });

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(15.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil ||
            self.context.activeCrossAspectBootstrap != transaction ||
            transaction.generation != generation ||
            transaction.stage !=
                MFSmallWindowCrossAspectBootstrapStageWaitingTargetWorkspace) {
            return;
        }
        NSDictionary<NSString *, id> *lastEvidence =
            [self crossAspectWorkspaceEvidenceForBundleIdentifier:
                transaction.targetBundleIdentifier
                                                       aspect:
                transaction.targetAspect];
        [transaction markFailedWithReason:@"target-workspace-timeout"];
        NSDictionary<NSString *, id> *snapshot =
            [transaction diagnosticSnapshot];
        NSString *rollbackBundle =
            transaction.sourceUnderlayBundleIdentifier;
        self.context.activeCrossAspectBootstrap = nil;
        self.context.ownerResolutionInFlight = NO;
        if (rollbackBundle.length > 0) {
            dispatch_async(self.context.workspaceOpenQueue, ^{
                @autoreleasepool {
                    MFOpenApplicationWithSystemWorkspace(rollbackBundle);
                }
            });
        }
        [self recordReportEvent:
            @"cross-aspect-bootstrap-target-timeout-v126"
                        details:@{
            @"transaction": snapshot,
            @"lastEvidence": lastEvidence ?: @{},
            @"sourceRollbackRequested": @(rollbackBundle.length > 0),
            @"floatingPresenterCreated": @NO,
            @"clientSurfaceRotationApplied": @NO
        }
                       terminal:YES];
    });
    return YES;
}

- (void)reconcileCrossAspectBootstrapForWorker:
            (MFSmallWindowService *)worker
                                               reason:(NSString *)reason {
    if (!self.routerMode || worker == nil) {
        return;
    }
    MFSmallWindowCrossAspectBootstrapTransaction *transaction =
        worker.context.activeCrossAspectBootstrap;
    if (transaction == nil || transaction.isTerminal) {
        return;
    }
    if (transaction.stage ==
            MFSmallWindowCrossAspectBootstrapStageWaitingTargetWorkspace) {
        NSDictionary<NSString *, id> *evidence =
            [worker crossAspectWorkspaceEvidenceForBundleIdentifier:
                transaction.targetBundleIdentifier
                                                       aspect:
                transaction.targetAspect];
        if (![evidence[@"ready"] boolValue]) {
            return;
        }
        BOOL accepted = [transaction
            markTargetWorkspaceReadyWithSceneIdentifier:
                evidence[@"sceneIdentifier"] ?: @""
                                           sceneToken:
                evidence[@"sceneToken"] ?: @""
                                          handleToken:
                evidence[@"handleToken"] ?: @""
                                         processToken:
                evidence[@"processToken"] ?: @""];
        if (!accepted) {
            return;
        }
        [worker recordReportEvent:
            @"cross-aspect-bootstrap-target-workspace-ready-v126"
                          details:@{
            @"reason": reason ?: @"unknown",
            @"transaction": [transaction diagnosticSnapshot],
            @"evidence": evidence,
            @"next": @"existing-workspace-full-to-floating-demotion"
        }
                         terminal:NO];
        worker.context.ownerResolutionLastFrontmostState =
            MFFrontmostApplicationResolutionStateUnresolved;
        worker.context.ownerResolutionLastFrontmostBundleIdentifier = @"";
        worker.context.ownerResolutionStableFrontmostSampleCount = 0;
        [worker resolveOpenOwnerForBundleIdentifier:
                    transaction.targetBundleIdentifier
                                         fromSource:
                    worker.context.crossAspectBootstrapRequestSource
                                         generation:
                    worker.context.ownerResolutionGeneration
                                            attempt:0];
        return;
    }
    if (transaction.stage !=
            MFSmallWindowCrossAspectBootstrapStageRestoringSourceUnderlay) {
        return;
    }
    NSDictionary<NSString *, id> *evidence =
        [worker crossAspectWorkspaceEvidenceForBundleIdentifier:
            transaction.sourceUnderlayBundleIdentifier
                                                   aspect:
            transaction.sourceAspect];
    if (![evidence[@"ready"] boolValue] ||
        ![transaction markSourceUnderlayReady] ||
        ![transaction markCompleted]) {
        return;
    }
    [worker.context.presenter reconcileDisplayWorkspaceForReason:
        @"cross-aspect-source-underlay-ready-v126"];
    NSDictionary<NSString *, id> *snapshot =
        [transaction diagnosticSnapshot];
    worker.context.activeCrossAspectBootstrap = nil;
    [worker recordReportEvent:@"cross-aspect-bootstrap-completed-v126"
                      details:@{
        @"reason": reason ?: @"unknown",
        @"transaction": snapshot,
        @"sourceEvidence": evidence,
        @"floatingPresenterRecreated": @NO,
        @"clientSurfaceRotationApplied": @NO
    }
                     terminal:NO];
    [self finishRouterTransitionForBundleIdentifier:
        worker.context.bundleIdentifier
                                             reason:
        @"floating-owner-committed-source-underlay-restored"];
}

- (BOOL)completeCrossAspectBootstrapAfterFloatingCommitForWorker:
            (MFSmallWindowService *)worker {
    if (!self.routerMode || worker == nil) {
        return NO;
    }
    MFSmallWindowCrossAspectBootstrapTransaction *transaction =
        worker.context.activeCrossAspectBootstrap;
    if (transaction == nil || ![transaction markFloatingCommitted]) {
        return NO;
    }
    [worker recordReportEvent:@"cross-aspect-bootstrap-floating-committed-v126"
                      details:@{
        @"transaction": [transaction diagnosticSnapshot],
        @"presenter": [worker.context.presenter diagnosticSnapshot] ?: @{},
        @"samePresenterWillSurviveUnderlayRestore": @YES,
        @"clientSurfaceRotationApplied": @NO
    }
                     terminal:NO];
    if (!transaction.restorationRequired) {
        [transaction markCompleted];
        [worker recordReportEvent:@"cross-aspect-bootstrap-completed-v126"
                          details:@{
            @"transaction": [transaction diagnosticSnapshot],
            @"sourceUnderlay": @"home",
            @"floatingPresenterRecreated": @NO
        }
                         terminal:NO];
        worker.context.activeCrossAspectBootstrap = nil;
        return NO;
    }
    if (![transaction markSourceRestoreRequestIssued]) {
        return NO;
    }
    NSString *sourceBundleIdentifier =
        transaction.sourceUnderlayBundleIdentifier;
    NSUInteger generation = transaction.generation;
    [worker recordReportEvent:
        @"cross-aspect-bootstrap-source-restore-started-v126"
                      details:@{
        @"transaction": [transaction diagnosticSnapshot],
        @"systemWorkspaceOpen": @YES,
        @"methodReturnIsCompletion": @NO
    }
                     terminal:NO];
    __weak MFSmallWindowService *weakWorker = worker;
    dispatch_async(worker.context.workspaceOpenQueue, ^{
        @autoreleasepool {
            __block BOOL reportedSuccess = NO;
            __block NSException *openException = nil;
            @try {
                reportedSuccess = MFOpenApplicationWithSystemWorkspace(
                    sourceBundleIdentifier);
            } @catch (NSException *exception) {
                openException = exception;
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                MFSmallWindowService *worker = weakWorker;
                if (worker == nil ||
                    worker.context.activeCrossAspectBootstrap != transaction ||
                    transaction.generation != generation) {
                    return;
                }
                [transaction markSourceRestoreMethodReturned:reportedSuccess
                                               exceptionName:openException.name];
                [worker recordReportEvent:
                    @"cross-aspect-bootstrap-source-restore-returned-v126"
                                  details:@{
                    @"transaction": [transaction diagnosticSnapshot],
                    @"methodReturnIsCompletion": @NO,
                    @"exceptionReason": openException.reason ?: @""
                }
                                 terminal:NO];
            });
        }
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(15.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        MFSmallWindowService *worker = weakWorker;
        if (worker == nil ||
            worker.context.activeCrossAspectBootstrap != transaction ||
            transaction.generation != generation ||
            transaction.stage !=
                MFSmallWindowCrossAspectBootstrapStageRestoringSourceUnderlay) {
            return;
        }
        NSDictionary<NSString *, id> *lastEvidence =
            [worker crossAspectWorkspaceEvidenceForBundleIdentifier:
                sourceBundleIdentifier
                                                       aspect:
                transaction.sourceAspect];
        [transaction markFailedWithReason:@"source-underlay-timeout"];
        NSDictionary<NSString *, id> *snapshot =
            [transaction diagnosticSnapshot];
        worker.context.activeCrossAspectBootstrap = nil;
        [worker recordReportEvent:
            @"cross-aspect-bootstrap-source-restore-timeout-v126"
                          details:@{
            @"transaction": snapshot,
            @"lastEvidence": lastEvidence ?: @{},
            @"healthyFloatingPreserved": @YES,
            @"fallbackUnderlay": @"home"
        }
                         terminal:NO];
        [self finishRouterTransitionForBundleIdentifier:
            worker.context.bundleIdentifier
                                                 reason:
            @"floating-owner-committed-source-restore-timeout"];
    });
    return YES;
}

- (void)handleCrossAspectBootstrapTerminalForWorker:
            (MFSmallWindowService *)worker
                                                event:(NSString *)event {
    MFSmallWindowCrossAspectBootstrapTransaction *transaction =
        worker.context.activeCrossAspectBootstrap;
    if (transaction == nil) {
        return;
    }
    NSString *sourceBundleIdentifier =
        transaction.sourceUnderlayBundleIdentifier;
    [transaction markFailedWithReason:event ?: @"terminal-event"];
    NSLog(@"[MeiFlow] small-window evidence stage=cross-aspect-bootstrap-v126 terminal=%@ transaction=%@ sourceRollbackRequested=%d floatingPresenterRecreated=0 clientSurfaceRotationApplied=0",
          event ?: @"",
          [transaction diagnosticSnapshot],
          sourceBundleIdentifier.length > 0);
    worker.context.activeCrossAspectBootstrap = nil;
    if (sourceBundleIdentifier.length == 0) {
        return;
    }
    dispatch_async(worker.context.workspaceOpenQueue, ^{
        @autoreleasepool {
            MFOpenApplicationWithSystemWorkspace(sourceBundleIdentifier);
        }
    });
}
