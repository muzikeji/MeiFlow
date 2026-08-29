- (void)beginColdBootstrapHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                              fromSource:
        (MFSmallWindowRequestSource)source {
    BOOL precondition = bundleIdentifier.length > 0 &&
        self.context.activeOpenRoute ==
            MFSmallWindowOpenRouteCrossAspectColdBootstrapHandoff &&
        self.context.activeOpenUsesBootstrapHandoff &&
        self.context.activeOpenUsesColdBootstrapHandoff &&
        self.context.openTransaction.state ==
            MFSmallWindowOpenTransactionStatePreparingUnderlay &&
        self.context.surfaceLease.owner ==
            MFSmallWindowSurfaceOwnerNone &&
        self.context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseIdle &&
        self.context.bootstrapUnderlayKind !=
            MFSmallWindowBootstrapUnderlayKindUnresolved &&
        MFSystemWorkspaceOpenContractAvailable();
    if (!precondition) {
        [self failColdBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                                  reason:
            @"cold-bootstrap-precondition-rejected-v185"
                                                 details:@{
            @"workspaceContract": @(
                MFSystemWorkspaceOpenContractAvailable()),
            @"openTransaction": [self.context.openTransaction
                diagnosticSnapshotAtDate:[NSDate date]],
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer],
                self.context.surfaceLeaseBundleIdentifier),
            @"bootstrapUnderlay": [self bootstrapUnderlaySnapshot]
        }];
        return;
    }

    NSInteger mainOrientation = UIInterfaceOrientationUnknown;
    NSDictionary<NSString *, id> *orientationDetails = nil;
    BOOL mainOrientationResolved =
        MFResolveMainDisplayInterfaceOrientation(
            &mainOrientation, &orientationDetails);
    NSDictionary<NSString *, id> *targetOrientationPolicy =
        MFSmallWindowInstalledOrientationPolicy(
            bundleIdentifier, mainOrientation) ?: @{};
    NSInteger targetAspectValue =
        [targetOrientationPolicy[@"aspectValue"] integerValue];
    BOOL targetAspectResolved =
        [targetOrientationPolicy[@"constrained"] boolValue] &&
        (targetAspectValue == MFSmallWindowOrientationAspectPortrait ||
         targetAspectValue == MFSmallWindowOrientationAspectLandscape);
    if (!targetAspectResolved) {
        [self failColdBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                                  reason:
            @"cold-bootstrap-target-aspect-unresolved-v185"
                                                 details:@{
            @"targetOrientationPolicy": targetOrientationPolicy,
            @"mainOrientationResolved": @(mainOrientationResolved),
            @"mainOrientation": @(mainOrientation)
        }];
        return;
    }

    self.context.bootstrapHandoffGeneration += 1;
    NSUInteger generation = self.context.bootstrapHandoffGeneration;
    NSUInteger openGeneration = self.context.openTransaction.generation;
    __weak typeof(self) weakSelf = self;
    NSString *reservation = [[MFSceneSurfaceHandoffRegistry sharedRegistry]
        reserveColdHandoffForBundleIdentifier:bundleIdentifier
                               openGeneration:openGeneration
                             targetAspectValue:targetAspectValue
                                      timeout:
            MFBootstrapHandoffReservationDuration
                             candidateHandler:
        ^(MFSceneSurfaceColdCandidate *candidate) {
            __strong typeof(weakSelf) self = weakSelf;
            if (self == nil) {
                return;
            }
            [self handleColdBootstrapCandidate:candidate
                              bundleIdentifier:bundleIdentifier
                                    generation:generation
                                       attempt:0];
        }];
    if (reservation.length == 0) {
        [self failColdBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                                  reason:
            @"cold-bootstrap-reservation-rejected-v185"
                                                 details:@{
            @"registry": [[MFSceneSurfaceHandoffRegistry sharedRegistry]
                diagnosticSnapshot],
            @"openGeneration": @(openGeneration),
            @"targetAspectValue": @(targetAspectValue)
        }];
        return;
    }

    self.context.activeOpenUsesBootstrapHandoff = YES;
    self.context.activeOpenUsesColdBootstrapHandoff = YES;
    self.context.bootstrapHandoffScheduleGeneration += 1;
    self.context.bootstrapHandoffPollIndex = 0;
    self.context.bootstrapHandoffStartedAt = [NSDate date];
    self.context.bootstrapHandoffRequestSource = source;
    self.context.bootstrapHandoffAssignmentSourceOffered = NO;
    self.context.bootstrapHandoffRestoreUnderlayAfterTargetAcquired = NO;
    self.context.bootstrapHandoffClientLayerHeldHidden = NO;
    self.context.bootstrapHandoffFinalGeometryPrepared = NO;
    self.context.bootstrapHandoffAtomicRevealReadySampleCount = 0;
    self.context.coldBootstrapReservationIdentifier = reservation;
    self.context.coldBootstrapStartedAt =
        self.context.bootstrapHandoffStartedAt;
    self.context.coldBootstrapCandidateReceived = NO;
    self.context.coldBootstrapExactIdentityBound = NO;
    self.context.coldBootstrapWorkspaceLaunchIssued = NO;
    self.context.coldBootstrapIdentityResolutionAttempt = 0;

    CGRect expectedDisplayBounds =
        UIScreen.mainScreen.coordinateSpace.bounds;
    BOOL expectedBoundsUsable = !CGRectIsEmpty(expectedDisplayBounds) &&
        CGRectGetWidth(expectedDisplayBounds) > 0.0 &&
        CGRectGetHeight(expectedDisplayBounds) > 0.0 &&
        fabs(CGRectGetWidth(expectedDisplayBounds) -
             CGRectGetHeight(expectedDisplayBounds)) > 0.5;
    BOOL expectedDisplayLandscape = expectedBoundsUsable &&
        CGRectGetWidth(expectedDisplayBounds) >
            CGRectGetHeight(expectedDisplayBounds);
    BOOL expectedOrientationLandscape = mainOrientationResolved &&
        UIInterfaceOrientationIsLandscape(
            (UIInterfaceOrientation)mainOrientation);
    BOOL expectedDisplayBasisValid = mainOrientationResolved &&
        expectedBoundsUsable &&
        expectedOrientationLandscape == expectedDisplayLandscape;
    self.context.bootstrapHandoffExpectedDisplayLandscape =
        expectedDisplayLandscape;
    self.context.bootstrapHandoffExpectedDisplayBasisValid =
        expectedDisplayBasisValid;
    if (!expectedDisplayBasisValid) {
        [self failColdBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                                  reason:
            @"cold-bootstrap-final-display-basis-unresolved-v185"
                                                 details:@{
            @"mainOrientationResolved": @(mainOrientationResolved),
            @"mainOrientation": @(mainOrientation),
            @"displayBounds": NSStringFromCGRect(expectedDisplayBounds),
            @"orientationDetails": orientationDetails ?: @{}
        }];
        return;
    }
    BOOL transactionAdvanced = [self.context.openTransaction advanceToState:
        MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease
                                    atDate:[NSDate date]];
    if (!transactionAdvanced) {
        [self failColdBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                                  reason:
            @"cold-bootstrap-transaction-wait-rejected-v185"
                                                 details:@{
            @"openTransaction": [self.context.openTransaction
                diagnosticSnapshotAtDate:[NSDate date]]
        }];
        return;
    }

    [self recordReportEvent:@"cold-bootstrap-reservation-armed-v185"
                    details:@{
        @"bundleIdentifier": bundleIdentifier,
        @"source": MFSmallWindowRequestSourceName(source),
        @"generation": @(generation),
        @"openGeneration": @(openGeneration),
        @"reservationIdentifier": reservation,
        @"targetAspectValue": @(targetAspectValue),
        @"displayBounds": NSStringFromCGRect(expectedDisplayBounds),
        @"reservationPrecedesWorkspaceLaunch": @YES,
        @"genericDirectPresenterAllowed": @NO,
        @"largeStartupPlaceholderUsed": @NO,
        @"createsSecondScene": @NO
    }
                   terminal:NO];
    NSLog(@"[MeiFlow] small-window evidence stage=cold-bootstrap-reservation-armed-v185 bundle=%@ generation=%lu openGeneration=%lu reservation=%@ targetAspect=%ld displayBounds=%@ reservationPrecedesWorkspaceLaunch=1 genericDirectPresenterAllowed=0 largeStartupPlaceholderUsed=0 createsSecondScene=0 businessMutation=bundle-consumer-pre-registration",
          bundleIdentifier,
          (unsigned long)generation,
          (unsigned long)openGeneration,
          reservation,
          (long)targetAspectValue,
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
            !self.context.activeOpenUsesColdBootstrapHandoff ||
            self.context.bootstrapHandoffGeneration != generation) {
            return;
        }
        self.context.coldBootstrapWorkspaceLaunchIssued = attempted && issued;
        [self recordReportEvent:
            @"cold-bootstrap-workspace-launch-issued-v185"
                        details:@{
            @"attempted": @(attempted),
            @"issued": @(issued),
            @"durationSeconds": @(duration),
            @"exceptionName": exception.name ?: @"",
            @"exceptionReason": exception.reason ?: @"",
            @"methodReturnIsOwnerCompletion": @NO
        }
                       terminal:NO];
        NSLog(@"[MeiFlow] small-window evidence stage=cold-bootstrap-workspace-launch-issued-v185 bundle=%@ generation=%lu attempted=%d issued=%d duration=%.3f exception=%@ reservationPrecededLaunch=1 returnIsOwnerCompletion=0 businessMutation=system-workspace-cold-launch",
              bundleIdentifier,
              (unsigned long)generation,
              attempted,
              issued,
              duration,
              exception.name ?: @"");
        if (attempted && (!issued || exception != nil)) {
            [self failColdBootstrapHandoffForBundleIdentifier:
                bundleIdentifier
                                                      reason:
                @"cold-bootstrap-workspace-launch-rejected-v185"
                                                     details:@{
                @"attempted": @(attempted),
                @"issued": @(issued),
                @"durationSeconds": @(duration),
                @"exceptionName": exception.name ?: @"",
                @"exceptionReason": exception.reason ?: @""
            }];
        }
    }];

    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MFBootstrapHandoffReservationDuration * NSEC_PER_SEC)
    ), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil ||
            !self.context.activeOpenUsesColdBootstrapHandoff ||
            self.context.bootstrapHandoffGeneration != generation ||
            ![self.context.coldBootstrapReservationIdentifier
                isEqualToString:reservation]) {
            return;
        }
        [self failColdBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                                  reason:
            @"cold-bootstrap-candidate-timeout-v185"
                                                 details:@{
            @"reservationIdentifier": reservation,
            @"timeoutSeconds": @(MFBootstrapHandoffReservationDuration),
            @"candidateReceived": @(
                self.context.coldBootstrapCandidateReceived),
            @"workspaceLaunchIssued": @(
                self.context.coldBootstrapWorkspaceLaunchIssued)
        }];
    });
}

- (void)handleColdBootstrapCandidate:
        (MFSceneSurfaceColdCandidate *)candidate
                            bundleIdentifier:(NSString *)bundleIdentifier
                                  generation:(NSUInteger)generation
                                     attempt:(NSUInteger)attempt {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleColdBootstrapCandidate:candidate
                              bundleIdentifier:bundleIdentifier
                                    generation:generation
                                       attempt:attempt];
        });
        return;
    }
    BOOL callbackCurrent = candidate != nil &&
        self.context.activeOpenUsesColdBootstrapHandoff &&
        self.context.activeOpenUsesBootstrapHandoff &&
        self.context.bootstrapHandoffGeneration == generation &&
        [self.context.coldBootstrapReservationIdentifier
            isEqualToString:candidate.reservationIdentifier] &&
        [self.context.bundleIdentifier isEqualToString:bundleIdentifier] &&
        [candidate.bundleIdentifier isEqualToString:bundleIdentifier] &&
        candidate.openGeneration ==
            self.context.openTransaction.generation;
    if (!callbackCurrent) {
        return;
    }
    if (attempt == 0) {
        self.context.coldBootstrapCandidateReceived = YES;
        [self recordReportEvent:@"cold-bootstrap-candidate-offered-v185"
                        details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"generation": @(generation),
            @"openGeneration": @(candidate.openGeneration),
            @"reservationIdentifier": candidate.reservationIdentifier,
            @"sceneToken": MFSmallWindowObjectToken(candidate.scene),
            @"nativeSourceSize":
                NSStringFromCGSize(candidate.nativeSourceSize)
        }
                       terminal:NO];
    }
    self.context.coldBootstrapIdentityResolutionAttempt = attempt;

    id scene = nil;
    id handle = nil;
    id clientProcess = nil;
    NSDictionary<NSString *, id> *identity = nil;
    BOOL unique = MFResolveUniqueApplicationSceneIdentity(
        bundleIdentifier, &scene, &handle, &clientProcess, &identity);
    identity = identity ?: @{};
    NSString *exceptionName =
        [identity[@"exceptionName"] isKindOfClass:NSString.class] ?
            identity[@"exceptionName"] : @"";
    NSString *managerClass =
        [identity[@"managerClass"] isKindOfClass:NSString.class] ?
            identity[@"managerClass"] : @"";
    BOOL managerGetterTransientNil =
        [identity[@"managerContractComplete"] boolValue] &&
        [identity[@"managerGetterInvoked"] boolValue] &&
        managerClass.length == 0 && exceptionName.length == 0;
    BOOL handlesGetterTransientNil =
        [identity[@"handlesContractComplete"] boolValue] &&
        [identity[@"handlesGetterInvoked"] boolValue] &&
        [identity[@"handlesReturnedNil"] boolValue] &&
        exceptionName.length == 0;
    MFSmallWindowColdIdentityResolutionInputs resolutionInputs = {
        .bundleMatches =
            [candidate.bundleIdentifier isEqualToString:
                self.context.openTransaction.bundleIdentifier],
        .generationMatches = candidate.openGeneration ==
            self.context.openTransaction.generation,
        .managerGetterTransientNil = managerGetterTransientNil,
        .handlesGetterTransientNil = handlesGetterTransientNil,
        .handlesEnumerable =
            [identity[@"handlesEnumerable"] boolValue],
        .enumerationCompleted =
            [identity[@"enumerationCompleted"] boolValue],
        .handleContractFailureCount =
            [identity[@"handleContractFailureCount"] unsignedIntegerValue],
        .targetHandleCount =
            [identity[@"targetHandleCount"] unsignedIntegerValue],
        .targetSceneCount =
            [identity[@"targetSceneCount"] unsignedIntegerValue],
        .uniqueIdentityComplete = unique,
        .candidateSceneMatches = unique && scene == candidate.scene,
        .retriesRemaining =
            attempt < MFSmallWindowMaximumOwnerResolutionRetries
    };
    MFSmallWindowColdIdentityResolutionDisposition disposition =
        MFSmallWindowClassifyColdIdentityResolution(resolutionInputs);
    if (disposition == MFSmallWindowColdIdentityResolutionRetry) {
        NSLog(@"[MeiFlow] small-window evidence stage=cold-bootstrap-identity-retry-v185 bundle=%@ generation=%lu openGeneration=%lu reservation=%@ attempt=%lu delay=%.3f managerGetterTransientNil=%d handlesGetterTransientNil=%d handlesEnumerable=%d enumerationCompleted=%d targetHandleCount=%lu targetSceneCount=%lu contractFailureCount=%lu ownerMutation=0 businessMutation=bounded-manager-index-stabilization",
              bundleIdentifier,
              (unsigned long)generation,
              (unsigned long)candidate.openGeneration,
              candidate.reservationIdentifier,
              (unsigned long)attempt,
              MFSmallWindowOwnerResolutionRetryInterval,
              managerGetterTransientNil,
              handlesGetterTransientNil,
              resolutionInputs.handlesEnumerable,
              resolutionInputs.enumerationCompleted,
              (unsigned long)resolutionInputs.targetHandleCount,
              (unsigned long)resolutionInputs.targetSceneCount,
              (unsigned long)resolutionInputs.handleContractFailureCount);
        dispatch_after(dispatch_time(
            DISPATCH_TIME_NOW,
            (int64_t)(MFSmallWindowOwnerResolutionRetryInterval *
                NSEC_PER_SEC)
        ), dispatch_get_main_queue(), ^{
            [self handleColdBootstrapCandidate:candidate
                              bundleIdentifier:bundleIdentifier
                                    generation:generation
                                       attempt:attempt + 1];
        });
        return;
    }
    if (disposition != MFSmallWindowColdIdentityResolutionAccept ||
        scene == nil || handle == nil || clientProcess == nil) {
        [self failColdBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                                  reason:
            @"cold-bootstrap-exact-identity-rejected-v185"
                                                 details:@{
            @"attempt": @(attempt),
            @"identity": identity,
            @"candidateSceneToken":
                MFSmallWindowObjectToken(candidate.scene),
            @"disposition": @(disposition)
        }];
        return;
    }

    NSString *sceneIdentifier =
        [identity[@"sceneIdentifier"] isKindOfClass:NSString.class] ?
            identity[@"sceneIdentifier"] : @"";
    NSString *sceneToken = MFSmallWindowObjectToken(scene);
    NSString *handleToken = MFSmallWindowObjectToken(handle);
    NSString *clientProcessToken =
        MFSmallWindowObjectToken(clientProcess);
    BOOL transactionBound = [self.context.openTransaction
        bindExpectedSceneIdentifier:sceneIdentifier
        sceneToken:sceneToken
        handleToken:handleToken
        clientProcessToken:clientProcessToken];
    if (!transactionBound) {
        [self failColdBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                                  reason:
            @"cold-bootstrap-transaction-identity-bind-rejected-v185"
                                                 details:@{
            @"identity": identity,
            @"openTransaction": [self.context.openTransaction
                diagnosticSnapshotAtDate:[NSDate date]]
        }];
        return;
    }
    BOOL registryBound = [[MFSceneSurfaceHandoffRegistry sharedRegistry]
        bindColdReservationIdentifier:candidate.reservationIdentifier
        scene:scene
        bundleIdentifier:bundleIdentifier
        openGeneration:candidate.openGeneration];
    if (!registryBound) {
        [self failColdBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                                  reason:
            @"cold-bootstrap-registry-identity-bind-rejected-v185"
                                                 details:@{
            @"identity": identity,
            @"registry": [[MFSceneSurfaceHandoffRegistry sharedRegistry]
                diagnosticSnapshot]
        }];
        return;
    }

    NSString *reservationIdentifier =
        self.context.coldBootstrapReservationIdentifier;
    self.context.bootstrapHandoffReservationIdentifier =
        reservationIdentifier;
    self.context.coldBootstrapReservationIdentifier = @"";
    self.context.coldBootstrapExactIdentityBound = YES;
    self.context.expectedDemotionScene = scene;
    self.context.expectedDemotionHandle = handle;
    self.context.expectedDemotionClientProcess = clientProcess;
    NSLog(@"[MeiFlow] small-window evidence stage=cold-bootstrap-exact-identity-bound-v185 bundle=%@ generation=%lu openGeneration=%lu reservation=%@ scene=%@ handle=%@ process=%@ attempt=%lu identityWasDeferred=1 reservationOwnershipTransferred=1 ownerMutation=0 businessMutation=freeze-exact-scene-identity",
          bundleIdentifier,
          (unsigned long)generation,
          (unsigned long)candidate.openGeneration,
          reservationIdentifier,
          sceneToken,
          handleToken,
          clientProcessToken,
          (unsigned long)attempt);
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
        [self failColdBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                                  reason:
            @"cold-bootstrap-exact-claim-prepare-rejected-v185"
                                                 details:@{
            @"identity": identity,
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer],
                self.context.surfaceLeaseBundleIdentifier)
        }];
    }
}

- (BOOL)cancelColdBootstrapHandoffWithReason:(NSString *)reason {
    BOOL wasActive =
        self.context.activeOpenUsesColdBootstrapHandoff ||
        self.context.coldBootstrapReservationIdentifier.length > 0;
    NSString *reservation =
        self.context.coldBootstrapReservationIdentifier ?: @"";
    MFSmallWindowWorkspaceIssuanceGate *issuanceGate =
        self.context.bootstrapWorkspaceIssuanceGate;
    BOOL issuanceCancelled = [issuanceGate cancelBeforeIssuance];
    BOOL issuanceBegan = issuanceGate.issuanceBegan;
    self.context.bootstrapWorkspaceIssuanceGate = nil;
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
    self.context.activeOpenUsesColdBootstrapHandoff = NO;
    self.context.coldBootstrapReservationIdentifier = @"";
    self.context.coldBootstrapStartedAt = nil;
    self.context.coldBootstrapCandidateReceived = NO;
    self.context.coldBootstrapExactIdentityBound = NO;
    self.context.coldBootstrapWorkspaceLaunchIssued = NO;
    self.context.coldBootstrapIdentityResolutionAttempt = 0;
    if (wasActive) {
        NSLog(@"[MeiFlow] small-window evidence stage=cold-bootstrap-cancelled-v185 bundle=%@ reason=%@ reservation=%@ identityBound=0 workspaceIssuanceCancelled=%d workspaceIssuanceBegan=%d businessMutation=bounded-pre-bind-cleanup",
              self.context.bundleIdentifier ?: @"",
              reason ?: @"",
              reservation,
              issuanceCancelled,
              issuanceBegan);
    }
    return wasActive;
}

- (BOOL)cancelAnyBootstrapHandoffWithReason:(NSString *)reason {
    if (self.context.coldBootstrapReservationIdentifier.length > 0) {
        return [self cancelColdBootstrapHandoffWithReason:reason];
    }
    BOOL wasCold = self.context.activeOpenUsesColdBootstrapHandoff;
    BOOL cancelled = [self cancelBootstrapHandoffWithReason:reason];
    self.context.activeOpenUsesColdBootstrapHandoff = NO;
    self.context.coldBootstrapReservationIdentifier = @"";
    self.context.coldBootstrapStartedAt = nil;
    self.context.coldBootstrapCandidateReceived = NO;
    self.context.coldBootstrapExactIdentityBound = NO;
    self.context.coldBootstrapWorkspaceLaunchIssued = NO;
    self.context.coldBootstrapIdentityResolutionAttempt = 0;
    return cancelled || wasCold;
}

- (void)failColdBootstrapHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                  reason:(NSString *)reason
                                                 details:
        (NSDictionary<NSString *, id> *)details {
    BOOL wasActive = [self cancelAnyBootstrapHandoffWithReason:reason];
    [self hideStartupPlaceholder];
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
            @"cold-bootstrap-failed"];
        [self recordReportEvent:@"cold-bootstrap-failed-v185"
                        details:[terminal copy]
                       terminal:YES];
        NSLog(@"[MeiFlow] small-window evidence stage=cold-bootstrap-failed-v185 bundle=%@ reason=%@ wasActive=%d underlayRestoreIssued=%d fullScreenCoverUsed=0 largeStartupPlaceholderUsed=0 genericDirectPresenterUsed=0 businessMutation=bounded-cold-bootstrap-rollback",
              bundleIdentifier ?: @"",
              reason ?: @"unknown",
              wasActive,
              issued);
    }];
}
