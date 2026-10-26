// The reset both cancels share (audit R11): the issuance gate and the
// registry reservation are cancelled, every warm hand-off field goes back
// to idle. The cold cancel adds its own fields after this.
- (void)resetBootstrapHandoffStateCancellingReservation:(NSString *)reservation
                                                  reason:(NSString *)reason
                                       issuanceCancelled:(BOOL *)issuanceCancelledOut
                                           issuanceBegan:(BOOL *)issuanceBeganOut {
    MFSmallWindowWorkspaceIssuanceGate *issuanceGate =
        self.context.bootstrapWorkspaceIssuanceGate;
    BOOL issuanceCancelled = [issuanceGate cancelBeforeIssuance];
    BOOL issuanceBegan = issuanceGate.issuanceBegan;
    self.context.bootstrapWorkspaceIssuanceGate = nil;
    if (issuanceCancelledOut != NULL) *issuanceCancelledOut = issuanceCancelled;
    if (issuanceBeganOut != NULL) *issuanceBeganOut = issuanceBegan;
    if (reservation.length > 0) {
        [[MFSceneSurfaceHandoffRegistry sharedRegistry]
            cancelReservationIdentifier:reservation
                                  reason:reason ?: @""];
    }
    self.context.bootstrapHandoffGeneration += 1;
    self.context.bootstrapHandoffScheduleGeneration += 1;
    self.context.bootstrapHandoffPollIndex = 0;
    self.context.bootstrapHandoffStartedAt = nil;
    self.context.bootstrapHandoffReservationIdentifier = @"";
    self.context.bootstrapHandoffAssignmentSourceOffered = NO;
    self.context.bootstrapHandoffRestoreUnderlayAfterTargetAcquired = NO;
    self.context.bootstrapHandoffClientLayerHeldHidden = NO;
    self.context.bootstrapHandoffFinalGeometryPrepared = NO;
    self.context.bootstrapHandoffExpectedDisplayLandscape = NO;
    self.context.bootstrapHandoffExpectedDisplayBasisValid = NO;
    self.context.bootstrapHandoffAtomicRevealReadySampleCount = 0;
    self.context.activeOpenUsesBootstrapHandoff = NO;
}

- (BOOL)cancelBootstrapHandoffWithReason:(NSString *)reason {
    BOOL wasActive = self.context.activeOpenUsesBootstrapHandoff ||
        self.context.bootstrapHandoffReservationIdentifier.length > 0;
    NSString *reservation =
        self.context.bootstrapHandoffReservationIdentifier ?: @"";
    BOOL issuanceCancelled = NO, issuanceBegan = NO;
    [self resetBootstrapHandoffStateCancellingReservation:reservation
                                                   reason:reason
                                        issuanceCancelled:&issuanceCancelled
                                            issuanceBegan:&issuanceBegan];
    if (wasActive) {
        NSLog(@"[MeiFlow] small-window evidence stage=bootstrap-handoff-cancelled-v182 bundle=%@ reason=%@ reservation=%@ workspaceIssuanceCancelled=%d workspaceIssuanceBegan=%d businessMutation=bounded-bootstrap-cleanup",
              self.context.bundleIdentifier ?: @"",
              reason ?: @"",
              reservation,
              issuanceCancelled,
              issuanceBegan);
    }
    return wasActive;
}

- (void)beginBootstrapHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                          fromSource:
        (MFSmallWindowRequestSource)source {
    id scene = self.context.expectedDemotionScene;
    id handle = self.context.expectedDemotionHandle;
    id clientProcess = self.context.expectedDemotionClientProcess;
    BOOL precondition = bundleIdentifier.length > 0 && scene != nil &&
        handle != nil && clientProcess != nil &&
        self.context.activeOpenRoute ==
            MFSmallWindowOpenRouteCrossAspectBootstrapHandoff &&
        self.context.openTransaction.state ==
            MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease &&
        self.context.surfaceLease.owner == MFSmallWindowSurfaceOwnerNone &&
        self.context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseIdle &&
        self.context.bootstrapUnderlayKind !=
            MFSmallWindowBootstrapUnderlayKindUnresolved &&
        MFSystemWorkspaceOpenContractAvailable();
    if (!precondition) {
        [self failBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                                 reason:
            @"bootstrap-handoff-precondition-rejected"
                                                details:@{
            @"workspaceContract": @(
                MFSystemWorkspaceOpenContractAvailable()),
            @"sceneToken": MFSmallWindowObjectToken(scene),
            @"handleToken": MFSmallWindowObjectToken(handle),
            @"processToken": MFSmallWindowObjectToken(clientProcess),
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer],
                self.context.surfaceLeaseBundleIdentifier),
            @"bootstrapUnderlay": [self bootstrapUnderlaySnapshot]
        }];
        return;
    }

    self.context.bootstrapHandoffGeneration += 1;
    NSUInteger generation = self.context.bootstrapHandoffGeneration;
    __weak typeof(self) weakSelf = self;
    NSString *reservation = [[MFSceneSurfaceHandoffRegistry sharedRegistry]
        reserveHandoffForScene:scene
                       timeout:MFBootstrapHandoffReservationDuration
            sourceOfferHandler:^(NSString *reservationIdentifier) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil) {
            return;
        }
        [self handleBootstrapHandoffAssignmentSourceOfferForBundleIdentifier:
            bundleIdentifier
                                                               generation:
            generation
                                                    reservationIdentifier:
            reservationIdentifier];
    }];
    if (reservation.length == 0) {
        [self failBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                                 reason:
            @"bootstrap-handoff-reservation-rejected"
                                                details:@{
            @"sceneToken": MFSmallWindowObjectToken(scene),
            @"registry": [[MFSceneSurfaceHandoffRegistry sharedRegistry]
                diagnosticSnapshot]
        }];
        return;
    }

    self.context.activeOpenUsesBootstrapHandoff = YES;
    self.context.bootstrapHandoffScheduleGeneration += 1;
    self.context.bootstrapHandoffPollIndex = 0;
    self.context.bootstrapHandoffStartedAt = [NSDate date];
    self.context.bootstrapHandoffReservationIdentifier = reservation;
    self.context.bootstrapHandoffRequestSource = source;
    self.context.bootstrapHandoffAssignmentSourceOffered = NO;
    self.context.bootstrapHandoffRestoreUnderlayAfterTargetAcquired = NO;
    self.context.bootstrapHandoffClientLayerHeldHidden = NO;
    self.context.bootstrapHandoffFinalGeometryPrepared = NO;
    self.context.bootstrapHandoffAtomicRevealReadySampleCount = 0;

    NSInteger mainOrientation = UIInterfaceOrientationUnknown;
    NSDictionary<NSString *, id> *orientationDetails = nil;
    BOOL mainOrientationResolved =
        MFResolveMainDisplayInterfaceOrientation(
            &mainOrientation, &orientationDetails);
    CGRect expectedDisplayBounds =
        UIScreen.mainScreen.coordinateSpace.bounds;
    BOOL expectedDisplayLandscape = CGRectGetWidth(expectedDisplayBounds)>CGRectGetHeight(expectedDisplayBounds);
    BOOL expectedDisplayBasisValid = mainOrientationResolved &&
        MFSmallWindowDisplayBasisMatchesOrientation(expectedDisplayBounds,mainOrientation);
    self.context.bootstrapHandoffExpectedDisplayLandscape =
        expectedDisplayLandscape;
    self.context.bootstrapHandoffExpectedDisplayBasisValid =
        expectedDisplayBasisValid;
    if (!expectedDisplayBasisValid) {
        [self failBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                                 reason:
            @"bootstrap-final-display-basis-unresolved-v184"
                                                details:@{
            @"mainOrientationResolved": @(mainOrientationResolved),
            @"mainOrientation": @(mainOrientation),
            @"displayBounds": NSStringFromCGRect(expectedDisplayBounds),
            @"orientationDetails": orientationDetails ?: @{}
        }];
        return;
    }
    NSDictionary<NSString *, id> *startDetails = @{
        @"bundleIdentifier": bundleIdentifier,
        @"source": MFSmallWindowRequestSourceName(source),
        @"sceneToken": MFSmallWindowObjectToken(scene),
        @"handleToken": MFSmallWindowObjectToken(handle),
        @"processToken": MFSmallWindowObjectToken(clientProcess),
        @"reservationIdentifier": reservation,
        @"reservationPrecedesWorkspaceActivation": @YES,
        @"mainOrientationResolved": @(mainOrientationResolved),
        @"mainOrientation": @(mainOrientation),
        @"mainDisplay": orientationDetails ?: @{},
        @"displayBounds": NSStringFromCGRect(expectedDisplayBounds),
        @"expectedDisplayLandscape": @(expectedDisplayLandscape),
        @"expectedDisplayBasisValid": @(expectedDisplayBasisValid),
        @"fullScreenCoverUsed": @NO,
        @"largeStartupPlaceholderUsed": @NO,
        @"busyIndicatorPolicy": @"launcher-owned-only",
        @"genericDirectPresenterAllowed": @NO,
        @"createsSecondScene": @NO,
        @"bootstrapUnderlay": [self bootstrapUnderlaySnapshot]
    };
    [self recordReportEvent:@"bootstrap-handoff-prearmed-v182"
                    details:startDetails
                   terminal:NO];
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=bootstrap-handoff-prearmed-v182 bundle=%@ generation=%lu scene=%@ handle=%@ process=%@ reservation=%@ mainOrientationResolved=%d mainOrientation=%ld displayBounds=%@ reservationPrecedesWorkspaceActivation=1 fullScreenCoverUsed=0 largeStartupPlaceholderUsed=0 busyIndicatorPolicy=launcher-owned-only genericDirectPresenterAllowed=0 createsSecondScene=0 businessMutation=system-warm-activation-plus-assignment-time-handoff",
          bundleIdentifier,
          (unsigned long)generation,
          MFSmallWindowObjectToken(scene),
          MFSmallWindowObjectToken(handle),
          MFSmallWindowObjectToken(clientProcess),
          reservation,
          mainOrientationResolved,
          (long)mainOrientation,
          NSStringFromCGRect(expectedDisplayBounds));

    [self issueBootstrapWorkspaceOpenForBundleIdentifier:bundleIdentifier
                                              generation:generation
                                   reservationIdentifier:reservation
                                              completion:
        ^(BOOL attempted,
          BOOL issued,
          NSTimeInterval duration,
          NSException *exception) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil ||
            !self.context.activeOpenUsesBootstrapHandoff ||
            self.context.bootstrapHandoffGeneration != generation) {
            return;
        }
        [self recordReportEvent:
            @"bootstrap-handoff-activation-returned-v182"
                        details:@{
            @"attempted": @(attempted),
            @"issued": @(issued),
            @"durationSeconds": @(duration),
            @"exceptionName": exception.name ?: @"",
            @"exceptionReason": exception.reason ?: @"",
            @"methodReturnIsOwnerCompletion": @NO
        }
                       terminal:NO];
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=bootstrap-handoff-activation-returned-v182 bundle=%@ generation=%lu attempted=%d issued=%d duration=%.3f exception=%@ ownerCompletion=0 businessMutation=0",
              bundleIdentifier,
              (unsigned long)generation,
              attempted,
              issued,
              duration,
              exception.name ?: @"");
    }];
    [self scheduleBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                               generation:generation
                                                    delay:0.0];
}

- (BOOL)prepareExactBootstrapClaimForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                scene:(id)scene
                                               handle:(id)handle
                                        clientProcess:(id)clientProcess
                                reservationIdentifier:
        (NSString *)reservationIdentifier
                                           fromSource:
        (MFSmallWindowRequestSource)source
                                           generation:(NSUInteger)generation {
    BOOL precondition = bundleIdentifier.length > 0 && scene != nil &&
        handle != nil && clientProcess != nil &&
        self.context.activeOpenUsesBootstrapHandoff &&
        self.context.bootstrapHandoffGeneration == generation &&
        [self.context.bootstrapHandoffReservationIdentifier
            isEqualToString:reservationIdentifier] &&
        !self.context.bootstrapHandoffAssignmentSourceOffered &&
        self.context.expectedDemotionScene == scene &&
        self.context.expectedDemotionHandle == handle &&
        self.context.expectedDemotionClientProcess == clientProcess &&
        self.context.openTransaction.state ==
            MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease;
    if (!precondition) {
        return NO;
    }

    self.context.bootstrapHandoffAssignmentSourceOffered = YES;
    self.context.bootstrapHandoffScheduleGeneration += 1;
    MFSmallWindowUnderlayPolicy underlayPolicy =
        self.context.bootstrapUnderlayKind ==
            MFSmallWindowBootstrapUnderlayKindApplication ?
                MFSmallWindowUnderlayPolicyPreserveCurrentApp :
                MFSmallWindowUnderlayPolicyHome;
    self.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
        MFSmallWindowSurfaceOwnerWorkspaceFull, underlayPolicy);
    self.context.surfaceLeaseGeneration += 1;
    BOOL leasePrepared = MFSmallWindowSurfaceLeaseBeginTransfer(
        [self.context surfaceLeasePointer],
        MFSmallWindowSurfaceOwnerMeiFlowFloating,
        underlayPolicy,
        self.context.surfaceLeaseGeneration);
    if (!leasePrepared) {
        return NO;
    }
    self.context.activeOpenUsesSceneSurfaceHandoff = YES;
    self.context.bootstrapHandoffRestoreUnderlayAfterTargetAcquired = YES;
    BOOL transactionAdvanced = [self.context.openTransaction advanceToState:
        MFSmallWindowOpenTransactionStatePreparingPresenter
                                    atDate:[NSDate date]];
    if (!transactionAdvanced) {
        MFSmallWindowSurfaceLeaseCancelTransfer(
            [self.context surfaceLeasePointer],
            self.context.surfaceLease.generation);
        return NO;
    }

    NSTimeInterval elapsed =
        self.context.bootstrapHandoffStartedAt == nil ? 0.0 :
            -self.context.bootstrapHandoffStartedAt.timeIntervalSinceNow;
    NSDictionary<NSString *, id> *readyDetails = @{
        @"bundleIdentifier": bundleIdentifier,
        @"elapsedSeconds": @(MAX(0.0, elapsed)),
        @"sceneToken": MFSmallWindowObjectToken(scene),
        @"handleToken": MFSmallWindowObjectToken(handle),
        @"processToken": MFSmallWindowObjectToken(clientProcess),
        @"reservationIdentifier": reservationIdentifier,
        @"reservationPrecededWorkspaceActivation": @YES,
        @"sourceAuthority": @"exact-assigned-presenter-host-context",
        @"waitedForMainDisplayReady": @NO,
        @"waitedForBridgeReady": @NO,
        @"coldBootstrap": @(
            self.context.activeOpenUsesColdBootstrapHandoff),
        @"identityWasDeferred": @(
            self.context.activeOpenUsesColdBootstrapHandoff),
        @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
            [self.context surfaceLeasePointer],
            self.context.surfaceLeaseBundleIdentifier),
        @"largeStartupPlaceholderUsed": @NO
    };
    [self recordReportEvent:
        @"bootstrap-handoff-assignment-source-ready-v182"
                    details:readyDetails
                   terminal:NO];
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=bootstrap-handoff-assignment-source-ready-v182 bundle=%@ generation=%lu elapsed=%.3f scene=%@ handle=%@ process=%@ reservation=%@ exactIdentity=1 coldBootstrap=%d identityWasDeferred=%d surfaceLeasePrepared=1 waitedForMainDisplayReady=0 waitedForBridgeReady=0 largeStartupPlaceholderUsed=0 nextStep=provider-waiter-authorizes-assignment-owner businessMutation=make-before-break-bootstrap",
          bundleIdentifier,
          (unsigned long)generation,
          elapsed,
          MFSmallWindowObjectToken(scene),
          MFSmallWindowObjectToken(handle),
          MFSmallWindowObjectToken(clientProcess),
          reservationIdentifier,
          self.context.activeOpenUsesColdBootstrapHandoff,
          self.context.activeOpenUsesColdBootstrapHandoff);
    self.context.bootstrapHandoffRequestSource = source;
    [self continueOpeningBundleIdentifier:bundleIdentifier
                               fromSource:source
                          exactSceneOnly:YES];
    return YES;
}

- (void)handleBootstrapHandoffAssignmentSourceOfferForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                     generation:
        (NSUInteger)generation
                                          reservationIdentifier:
        (NSString *)reservationIdentifier {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleBootstrapHandoffAssignmentSourceOfferForBundleIdentifier:
                bundleIdentifier
                                                                 generation:
                generation
                                                      reservationIdentifier:
                reservationIdentifier];
        });
        return;
    }
    if (!self.context.activeOpenUsesBootstrapHandoff ||
        self.context.bootstrapHandoffGeneration != generation ||
        ![self.context.bootstrapHandoffReservationIdentifier
            isEqualToString:reservationIdentifier] ||
        self.context.bootstrapHandoffAssignmentSourceOffered) {
        return;
    }
    id scene = nil;
    id handle = nil;
    id clientProcess = nil;
    NSDictionary<NSString *, id> *identity = nil;
    BOOL unique = MFResolveUniqueApplicationSceneIdentity(
        bundleIdentifier, &scene, &handle, &clientProcess, &identity);
    BOOL exactIdentity = unique &&
        scene == self.context.expectedDemotionScene &&
        handle == self.context.expectedDemotionHandle &&
        clientProcess == self.context.expectedDemotionClientProcess;
    NSTimeInterval elapsed =
        self.context.bootstrapHandoffStartedAt == nil ? 0.0 :
            -self.context.bootstrapHandoffStartedAt.timeIntervalSinceNow;
    if (!exactIdentity) {
        [self failBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                                 reason:
            @"bootstrap-handoff-assignment-identity-rejected-v182"
                                                details:@{
            @"identity": identity ?: @{},
            @"elapsedSeconds": @(MAX(0.0, elapsed)),
            @"reservationIdentifier": reservationIdentifier ?: @""
        }];
        return;
    }

    BOOL prepared = [self
        prepareExactBootstrapClaimForBundleIdentifier:bundleIdentifier
                                               scene:scene
                                              handle:handle
                                       clientProcess:clientProcess
                               reservationIdentifier:reservationIdentifier
                                          fromSource:
            self.context.bootstrapHandoffRequestSource
                                          generation:generation];
    if (!prepared) {
        [self failBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                                 reason:
            @"bootstrap-handoff-exact-claim-prepare-rejected-v185"
                                                details:@{
            @"identity": identity ?: @{},
            @"elapsedSeconds": @(MAX(0.0, elapsed)),
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer],
                self.context.surfaceLeaseBundleIdentifier)
        }];
        return;
    }
}

- (void)scheduleBootstrapHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                           generation:(NSUInteger)generation
                                                delay:(NSTimeInterval)delay {
    if (!self.context.activeOpenUsesBootstrapHandoff ||
        self.context.bootstrapHandoffGeneration != generation) {
        return;
    }
    self.context.bootstrapHandoffScheduleGeneration += 1;
    NSUInteger scheduleGeneration =
        self.context.bootstrapHandoffScheduleGeneration;
    NSTimeInterval boundedDelay = isfinite(delay) ?
        MIN(MAX(delay, 0.0), 0.25) : 0.25;
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(boundedDelay * NSEC_PER_SEC)
    ), dispatch_get_main_queue(), ^{
        if (!self.context.activeOpenUsesBootstrapHandoff ||
            self.context.bootstrapHandoffGeneration != generation ||
            self.context.bootstrapHandoffScheduleGeneration !=
                scheduleGeneration) {
            return;
        }
        NSUInteger pollIndex =
            self.context.bootstrapHandoffPollIndex;
        self.context.bootstrapHandoffPollIndex += 1;
        [self pollBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                              generation:generation
                                               pollIndex:pollIndex];
    });
}

- (void)pollBootstrapHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                          generation:(NSUInteger)generation
                                           pollIndex:(NSUInteger)pollIndex {
    if (!self.context.activeOpenUsesBootstrapHandoff ||
        self.context.bootstrapHandoffGeneration != generation) {
        return;
    }
    id expectedScene = self.context.expectedDemotionScene;
    id expectedHandle = self.context.expectedDemotionHandle;
    id expectedProcess = self.context.expectedDemotionClientProcess;
    id scene = nil;
    id handle = nil;
    id clientProcess = nil;
    NSDictionary<NSString *, id> *identity = nil;
    BOOL unique = MFResolveUniqueApplicationSceneIdentity(
        bundleIdentifier, &scene, &handle, &clientProcess, &identity);
    BOOL exactIdentity = unique && scene == expectedScene &&
        handle == expectedHandle && clientProcess == expectedProcess;
    NSDictionary<NSString *, id> *lifecycle =
        MFApplicationSceneLifecycleSnapshot(scene) ?: @{};
    NSDictionary<NSString *, id> *bridge =
        [MFSceneStateBridge latestForegroundState] ?: @{};
    NSString *sceneIdentifier = [identity[@"sceneIdentifier"]
        isKindOfClass:NSString.class] ? identity[@"sceneIdentifier"] : @"";
    NSString *bridgeBundle = [bridge[@"bundleIdentifier"]
        isKindOfClass:NSString.class] ? bridge[@"bundleIdentifier"] : @"";
    NSString *bridgeScene = [bridge[@"sceneIdentifier"]
        isKindOfClass:NSString.class] ? bridge[@"sceneIdentifier"] : @"";
    NSDate *bridgeReceivedAt = [bridge[@"receivedAt"]
        isKindOfClass:NSDate.class] ? bridge[@"receivedAt"] : nil;
    BOOL bridgeBelongsToActivation = bridgeReceivedAt != nil &&
        self.context.bootstrapHandoffStartedAt != nil &&
        [bridgeReceivedAt compare:
            self.context.bootstrapHandoffStartedAt] != NSOrderedAscending;
    BOOL exactBridge = bridgeBelongsToActivation &&
        [bridge[@"active"] boolValue] &&
        [bridgeBundle isEqualToString:bundleIdentifier] &&
        sceneIdentifier.length > 0 &&
        [bridgeScene isEqualToString:sceneIdentifier];

    NSInteger mainOrientation = UIInterfaceOrientationUnknown;
    NSDictionary<NSString *, id> *mainOrientationDetails = nil;
    BOOL mainOrientationResolved =
        MFResolveMainDisplayInterfaceOrientation(
            &mainOrientation, &mainOrientationDetails);
    NSDictionary<NSString *, id> *orientationPolicy =
        MFSmallWindowInstalledOrientationPolicy(
            bundleIdentifier, mainOrientation) ?: @{};
    MFSmallWindowOrientationAspect requiredAspect =
        (MFSmallWindowOrientationAspect)[
            orientationPolicy[@"aspectValue"] integerValue];
    MFSmallWindowOrientationSize bridgeSize = {
        [bridge[@"width"] doubleValue],
        [bridge[@"height"] doubleValue]
    };
    CGSize displaySize = UIScreen.mainScreen.bounds.size;
    BOOL bridgeAspectMatches = exactBridge &&
        MFSmallWindowOrientationAspectMatchesSize(
            requiredAspect, bridgeSize);
    BOOL mainDisplayAspectMatches = mainOrientationResolved &&
        MFSmallWindowOrientationAspectMatchesSize(
            requiredAspect,
            (MFSmallWindowOrientationSize){
                displaySize.width, displaySize.height});
    NSString *frontmost = MFFrontmostApplicationBundleIdentifier();
    BOOL workspacePrimary =
        [frontmost isEqualToString:bundleIdentifier];
    BOOL lifecycleReady = [lifecycle[@"evidenceComplete"] boolValue] &&
        [lifecycle[@"foreground"] boolValue] &&
        ![lifecycle[@"backgrounded"] boolValue] &&
        [lifecycle[@"contentState"] integerValue] == 2 &&
        [lifecycle[@"processRunning"] boolValue] &&
        [lifecycle[@"processForeground"] boolValue] &&
        [lifecycle[@"processVisibility"] integerValue] == 2;
    BOOL ready = exactIdentity && workspacePrimary && lifecycleReady &&
        bridgeAspectMatches && mainDisplayAspectMatches;
    NSTimeInterval elapsed =
        self.context.bootstrapHandoffStartedAt == nil ? 0.0 :
            -self.context.bootstrapHandoffStartedAt.timeIntervalSinceNow;
    NSDictionary<NSString *, id> *sample = @{
        @"pollIndex": @(pollIndex),
        @"elapsedSeconds": @(MAX(0.0, elapsed)),
        @"uniqueIdentity": @(unique),
        @"exactIdentity": @(exactIdentity),
        @"sceneToken": MFSmallWindowObjectToken(scene),
        @"handleToken": MFSmallWindowObjectToken(handle),
        @"processToken": MFSmallWindowObjectToken(clientProcess),
        @"frontmostBundleIdentifier": frontmost ?: @"",
        @"workspacePrimary": @(workspacePrimary),
        @"lifecycleReady": @(lifecycleReady),
        @"bridgeBelongsToActivation": @(bridgeBelongsToActivation),
        @"exactBridge": @(exactBridge),
        @"bridgeBounds": NSStringFromCGSize(CGSizeMake(
            bridgeSize.width, bridgeSize.height)),
        @"bridgeAspectMatches": @(bridgeAspectMatches),
        @"mainOrientationResolved": @(mainOrientationResolved),
        @"mainOrientation": @(mainOrientation),
        @"mainDisplayBounds": NSStringFromCGRect(UIScreen.mainScreen.bounds),
        @"mainDisplayAspectMatches": @(mainDisplayAspectMatches),
        @"orientationPolicy": orientationPolicy,
        @"ready": @(ready)
    };
    if (pollIndex == 0 || pollIndex % 10 == 0 || ready) {
        [self recordReportEvent:@"bootstrap-handoff-watchdog-sample-v182"
                        details:sample
                       terminal:NO];
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=bootstrap-handoff-watchdog-sample-v182 bundle=%@ generation=%lu poll=%lu elapsed=%.3f exactIdentity=%d workspacePrimary=%d lifecycleReady=%d exactBridge=%d bridgeBounds=%@ bridgeAspectMatch=%d mainOrientationResolved=%d mainOrientation=%ld mainDisplayBounds=%@ mainDisplayAspectMatch=%d ready=%d reservation=%@ assignmentSourceOffered=%d fullScreenCoverUsed=0 largeStartupPlaceholderUsed=0 businessMutation=0",
              bundleIdentifier,
              (unsigned long)generation,
              (unsigned long)pollIndex,
              elapsed,
              exactIdentity,
              workspacePrimary,
              lifecycleReady,
              exactBridge,
              sample[@"bridgeBounds"],
              bridgeAspectMatches,
              mainOrientationResolved,
              (long)mainOrientation,
              sample[@"mainDisplayBounds"],
              mainDisplayAspectMatches,
              ready,
              self.context.bootstrapHandoffReservationIdentifier ?: @"",
              self.context.bootstrapHandoffAssignmentSourceOffered);
    }

    if (unique && !exactIdentity) {
        [self failBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                                 reason:
            @"bootstrap-handoff-exact-identity-drift-v182"
                                                details:sample];
        return;
    }
    if (ready && !self.context.bootstrapHandoffAssignmentSourceOffered) {
        [self failBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                                 reason:
            @"bootstrap-handoff-assignment-source-missed-v182"
                                                details:@{
            @"sample": sample,
            @"legacySourceReadyFallbackUsed": @NO,
            @"genericDirectPresenterUsed": @NO
        }];
        return;
    }
    if (elapsed >= MFBootstrapHandoffMaximumDuration) {
        [self failBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                                 reason:
            @"bootstrap-handoff-assignment-source-timeout-v182"
                                                details:@{
            @"lastSample": sample,
            @"timeoutSeconds": @(MFBootstrapHandoffMaximumDuration)
        }];
        return;
    }
    [self scheduleBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                               generation:generation
                                                    delay:
        MFBootstrapHandoffPollInterval];
}

- (void)failBootstrapHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                              reason:(NSString *)reason
                                             details:
        (NSDictionary<NSString *, id> *)details {
    [self finishFailedBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                                   reason:reason
                                                  details:details
                                      underlayClearReason:@"bootstrap-handoff-failed"
                                              reportEvent:@"bootstrap-handoff-failed-v182"
                                                 logStage:@"bootstrap-handoff-failed-v182"
                                              logMutation:@"bounded-bootstrap-rollback"];
}

// The failure path both bootstrap hand-offs share (audit R11): cancel
// whichever reservation owns the open, cancel a surface transfer in
// flight, finish the open transaction, restore the expected underlay, then
// record the terminal report and log under the caller's names.
- (void)finishFailedBootstrapHandoffForBundleIdentifier:(NSString *)bundleIdentifier
                                                  reason:(NSString *)reason
                                                 details:(NSDictionary<NSString *, id> *)details
                                     underlayClearReason:(NSString *)underlayClearReason
                                             reportEvent:(NSString *)reportEvent
                                                logStage:(NSString *)logStage
                                             logMutation:(NSString *)logMutation {
    BOOL wasActive = [self cancelAnyBootstrapHandoffWithReason:reason];

    if (self.context.surfaceLease.transferPhase !=
            MFSmallWindowSurfaceTransferPhaseIdle) {
        MFSmallWindowSurfaceLeaseCancelTransfer(
            [self.context surfaceLeasePointer],
            self.context.surfaceLease.generation);
    }
    [self finishOpenTransactionWithFailureReason:reason];
    [self restoreExpectedUnderlayAfterBootstrapFailureForBundleIdentifier:
            bundleIdentifier
                                               completion:
        ^(BOOL issued, NSDictionary<NSString *, id> *underlay) {
        NSMutableDictionary<NSString *, id> *terminal =
            [details mutableCopy] ?: [NSMutableDictionary dictionary];
        terminal[@"reason"] = reason ?: @"unknown";
        terminal[@"wasActive"] = @(wasActive);
        terminal[@"underlayRestoreIssued"] = @(issued);
        terminal[@"underlayRestore"] = underlay ?: @{};
        terminal[@"fullScreenCoverUsed"] = @NO;
        terminal[@"genericDirectPresenterUsed"] = @NO;
        [self clearBootstrapUnderlayWithReason:
            underlayClearReason];
        [self recordReportEvent:reportEvent
                        details:[terminal copy]
                       terminal:YES];
        NSLog(@"[MeiFlow] small-window evidence stage=%@ bundle=%@ reason=%@ wasActive=%d underlayRestoreIssued=%d fullScreenCoverUsed=0 largeStartupPlaceholderUsed=0 genericDirectPresenterUsed=0 businessMutation=%@",
              logStage,
              bundleIdentifier ?: @"",
              reason ?: @"unknown",
              wasActive,
              issued,
              logMutation);
    }];
}
