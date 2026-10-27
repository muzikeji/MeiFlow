- (void)handleScenePresenterOwnerObservation:
        (NSDictionary<NSString *, id> *)observation {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleScenePresenterOwnerObservation:observation];
        });
        return;
    }
    if (!self.isRootService ||
        ![observation isKindOfClass:NSDictionary.class]) {
        return;
    }

    NSString *observationMode =
        [observation[@"observationMode"] isKindOfClass:NSString.class] ?
            observation[@"observationMode"] : @"";
    BOOL setterShadowMode = [observationMode isEqualToString:
        @"setter-shadow-v1"];
    BOOL setterShadowDiagnostic = [observationMode isEqualToString:
        @"setter-shadow-diagnostic"];
    NSString *oldPresenterToken = setterShadowMode ?
        observation[@"shadowPreviousPresenterToken"] :
        observation[@"oldPresenterToken"];
    oldPresenterToken =
        [oldPresenterToken isKindOfClass:NSString.class] ?
            oldPresenterToken : @"";
    NSString *newPresenterToken = setterShadowMode ?
        observation[@"shadowNewPresenterToken"] :
        observation[@"newPresenterToken"];
    newPresenterToken =
        [newPresenterToken isKindOfClass:NSString.class] ?
            newPresenterToken : @"";
    BOOL reportablePresenterChange = oldPresenterToken.length > 0 &&
        newPresenterToken.length > 0 &&
        ![oldPresenterToken isEqualToString:newPresenterToken];
    NSMutableArray<NSString *> *observerGateFailures =
        [NSMutableArray array];
    if (![observation[@"originalReturned"] boolValue]) {
        [observerGateFailures addObject:@"original-not-returned"];
    }
    if (![observation[@"observerOnly"] boolValue] ||
        [observation[@"argumentsMutated"] boolValue] ||
        [observation[@"ownerStateMutated"] boolValue]) {
        [observerGateFailures addObject:@"observer-contract-invalid"];
    }
    if (![observation[@"setterRanOnMainThread"] boolValue]) {
        [observerGateFailures addObject:@"setter-off-main"];
    }
    if (setterShadowMode) {
        if (![observation[@"authoritativeForTakeover"] boolValue] ||
            ![observation[@"mutationEligible"] boolValue] ||
            ![observation[@"shadowAuthorityCandidate"] boolValue] ||
            ![observation[@"shadowEvidenceAuthoritative"] boolValue]) {
            [observerGateFailures addObject:@"setter-shadow-not-authoritative"];
        }
        if (![observation[@"shadowKnownBefore"] boolValue] ||
            ![observation[@"shadowContinuityValidBefore"] boolValue] ||
            [observation[@"shadowSequence"] unsignedIntegerValue] < 2) {
            [observerGateFailures addObject:@"setter-shadow-unseeded"];
        }
        if (![observation[@"shadowSceneObjectsExact"] boolValue] ||
            ![observation[@"shadowTargetIntegrityValid"] boolValue] ||
            ![observation[@"shadowInvocationContinuitySafe"] boolValue]) {
            [observerGateFailures addObject:@"setter-shadow-scene-mismatch"];
        }
        if ([observation[@"prioritizedGetterAvailable"] boolValue] ||
            [observation[@"oldPresenterGetterSucceeded"] boolValue] ||
            [observation[@"currentPresenterGetterSucceeded"] boolValue] ||
            [observation[@"postCurrentMatchesArgument"] boolValue] ||
            observation[@"oldPresenterObject"] != NSNull.null ||
            observation[@"currentPresenterObject"] != NSNull.null) {
            [observerGateFailures addObject:
                @"setter-shadow-faked-getter-evidence"];
        }
        if (observation[@"shadowCapabilityObject"] == nil ||
            observation[@"shadowCapabilityObject"] == NSNull.null ||
            observation[@"shadowOwnerEpochObject"] == nil ||
            observation[@"shadowOwnerEpochObject"] == NSNull.null ||
            observation[@"shadowHookTargetClassObject"] == nil ||
            observation[@"shadowHookTargetClassObject"] == NSNull.null) {
            [observerGateFailures addObject:
                @"setter-shadow-capability-missing"];
        }
    } else if (setterShadowDiagnostic) {
        [observerGateFailures addObject:@"setter-shadow-diagnostic-only"];
    } else {
        if (![observation[@"prioritizedGetterAvailable"] boolValue]) {
            [observerGateFailures addObject:@"prioritized-getter-unavailable"];
        }
        if (![observation[@"oldPresenterGetterSucceeded"] boolValue]) {
            [observerGateFailures addObject:@"old-presenter-read-failed"];
        }
        if (![observation[@"currentPresenterGetterSucceeded"] boolValue]) {
            [observerGateFailures addObject:@"current-presenter-read-failed"];
        }
        if (![observation[@"postCurrentMatchesArgument"] boolValue]) {
            [observerGateFailures addObject:@"post-current-mismatch"];
        }
    }
    if (observerGateFailures.count > 0) {
        if (reportablePresenterChange) {
            NSLog(@"[MeiFlow] small-window presenter-owner-observer stage=takeover-admission-rejected reasons=%@ old=%@ new=%@ current=%@ newClass=%@ scene=%@ ownerScene=%@ setterMain=%@ getterTypes=%@",
                  observerGateFailures,
                  oldPresenterToken,
                  newPresenterToken,
                  observation[@"currentPresenterToken"] ?: @"",
                  observation[@"newPresenterClass"] ?: @"",
                  observation[@"sceneToken"] ?: @"",
                  observation[@"ownerSceneToken"] ?: @"",
                  observation[@"setterRanOnMainThread"] ?: @NO,
                  observation[@"prioritizedGetterTypes"] ?: @"");
        }
        return;
    }

    id oldPresenter = setterShadowMode ?
        observation[@"shadowPreviousPresenterObject"] :
        observation[@"oldPresenterObject"];
    id newPresenter = setterShadowMode ?
        observation[@"shadowNewPresenterObject"] :
        observation[@"newPresenterObject"];
    id currentPresenter = setterShadowMode ? nil :
        observation[@"currentPresenterObject"];
    oldPresenter = oldPresenter == NSNull.null ? nil : oldPresenter;
    newPresenter = newPresenter == NSNull.null ? nil : newPresenter;
    currentPresenter = currentPresenter == NSNull.null ? nil :
        currentPresenter;
    BOOL rawObjectEvidenceValid = oldPresenter != nil &&
        newPresenter != nil && oldPresenter != newPresenter &&
        (setterShadowMode || currentPresenter == newPresenter);
    if (!rawObjectEvidenceValid) {
        if (reportablePresenterChange) {
            NSLog(@"[MeiFlow] small-window presenter-owner-observer stage=takeover-admission-rejected reasons=(raw-object-evidence-invalid) old=%@ new=%@ current=%@",
                  oldPresenterToken,
                  newPresenterToken,
                  observation[@"currentPresenterToken"] ?: @"");
        }
        return;
    }
    if (setterShadowMode) {
        id shadowNewPresenter = newPresenter;
        if (observation[@"newPresenterObject"] != shadowNewPresenter ||
            ![oldPresenterToken isEqualToString:
                observation[@"shadowPreviousPresenterToken"] ?: @""] ||
            ![newPresenterToken isEqualToString:
                observation[@"shadowNewPresenterToken"] ?: @""]) {
            NSLog(@"[MeiFlow] small-window presenter-owner-observer stage=takeover-admission-rejected reasons=(setter-shadow-raw-evidence-invalid) old=%@ new=%@ sequence=%@",
                  oldPresenterToken,
                  newPresenterToken,
                  observation[@"shadowSequence"] ?: @0);
            return;
        }
    }

    id presenterScene = observation[@"sceneObject"];
    id ownerScene = observation[@"ownerSceneObject"];
    id shadowPreviousScene =
        observation[@"shadowPreviousPresenterSceneObject"];
    NSMutableArray<NSDictionary<NSString *, id> *> *candidateDiagnostics =
        [NSMutableArray array];
    for (MFSmallWindowService *worker in
            [self.routingComponent.bundleSessionsSnapshot copy]) {
        MFSmallWindowSessionContext *context = worker.context;
        MFSmallWindowSessionRecord *record = context == nil ? nil :
            [self.routingComponent.sessionRegistry recordForBundleIdentifier:
                context.bundleIdentifier];
        MFSmallWindowCoordinator *coordinator = context.coordinator;
        MFSmallWindowShellPresenter *presenter = context.presenter;
        id<MFHostedSceneSession> session = coordinator.activeSession;
        id sessionScene = [session respondsToSelector:@selector(sceneObject)] ?
            session.sceneObject : nil;
        id sessionHandle =
            [session respondsToSelector:@selector(sceneHandleObject)] ?
                session.sceneHandleObject : nil;
        id sessionPresenter =
            [session respondsToSelector:@selector(scenePresenterObject)] ?
                session.scenePresenterObject : nil;
        BOOL presenterSceneExact = sessionScene != nil &&
            presenterScene != nil && presenterScene != NSNull.null &&
            presenterScene == sessionScene;
        BOOL ownerSceneConsistent = setterShadowMode ?
            ownerScene != nil && ownerScene != NSNull.null &&
                ownerScene == sessionScene :
            ownerScene == nil || ownerScene == NSNull.null ||
                ownerScene == sessionScene;
        BOOL shadowPreviousSceneConsistent = !setterShadowMode ||
            (shadowPreviousScene != nil &&
             shadowPreviousScene != NSNull.null &&
             shadowPreviousScene == sessionScene);
        BOOL exactObservedScene = presenterSceneExact &&
            ownerSceneConsistent && shadowPreviousSceneConsistent;
        MFSmallWindowIdentityValue *expectedIdentity =
            [[MFSmallWindowIdentityValue alloc]
                initWithBundleIdentifier:record.bundleIdentifier
                               sceneToken:record.sceneToken
                              handleToken:record.handleToken
                             processToken:record.processToken
                               generation:record.operationGeneration
                                    owner:MFSmallWindowValidationOwnerFloating
                                    phase:MFSmallWindowValidationPhaseExternalHandoff];
        MFSmallWindowIdentityValue *observedIdentity =
            [[MFSmallWindowIdentityValue alloc]
                initWithBundleIdentifier:session.bundleIdentifier
                               sceneToken:MFSmallWindowObjectToken(sessionScene)
                              handleToken:MFSmallWindowObjectToken(sessionHandle)
                             processToken:MFSmallWindowSessionProcessToken(session)
                               generation:record.operationGeneration
                                    owner:MFSmallWindowValidationOwnerFloating
                                    phase:MFSmallWindowValidationPhaseExternalHandoff];
        MFSmallWindowValidationResult *identityResult =
            MFSmallWindowValidateIdentity(expectedIdentity, observedIdentity);
        BOOL exactIdentity = identityResult.valid;
        BOOL exactObjectGraph = record != nil &&
            record.sessionContext == context &&
            [self.routingComponent bundleSessionForBundleIdentifier:context.bundleIdentifier] == worker &&
            record.coordinator == coordinator && record.presenter == presenter &&
            coordinator != nil && presenter != nil && session != nil &&
            sessionPresenter == oldPresenter;
        BOOL floatingRole = record.presentation ==
                MFSmallWindowSessionPresentationLightweight ||
            record.presentation == MFSmallWindowSessionPresentationMini ||
            record.presentation == MFSmallWindowSessionPresentationEdgeHidden;
        BOOL settledSource = !record.isTransitionInFlight &&
            !context.isTransitionInFlight &&
            context.activeWorkspaceHandoff == nil;
        BOOL leaseStable =
            MFSmallWindowSurfaceLeaseIsValid([context surfaceLeasePointer]) &&
            context.surfaceLease.owner ==
                MFSmallWindowSurfaceOwnerMeiFlowFloating &&
            context.surfaceLease.transferPhase ==
                MFSmallWindowSurfaceTransferPhaseIdle;
        NSDictionary<NSString *, id> *contract = nil;
        NSError *contractError = nil;
        BOOL authoritativeOwnerLoss = exactObjectGraph && floatingRole &&
            exactObservedScene && exactIdentity && leaseStable;
        if (reportablePresenterChange && presenterSceneExact &&
            context != nil) {
            MFVerboseLog(@"[MeiFlow] small-window evidence stage=opening-priority-witness-v120 bundle=%@ observationMode=%@ authoritativeObservation=%d old=%@ new=%@ sessionPresenter=%@ oldMatchesSessionPresenter=%d newMatchesSessionPresenter=%d recordPresentation=%@ recordTransition=%d contextTransition=%d settledSource=%d exactObservedScene=%d exactIdentity=%d exactObjectGraph=%d floatingRole=%d leaseStable=%d leaseOwner=%ld leaseTarget=%ld leasePhase=%ld leaseGeneration=%lu authoritativeOwnerLoss=%d businessMutation=0",
                  context.bundleIdentifier ?: @"",
                  observationMode ?: @"",
                  [observation[@"authoritativeForTakeover"] boolValue],
                  oldPresenterToken,
                  newPresenterToken,
                  MFSmallWindowObjectToken(sessionPresenter),
                  sessionPresenter == oldPresenter,
                  sessionPresenter == newPresenter,
                  MFSmallWindowPresentationName(record.presentation),
                  record.isTransitionInFlight,
                  context.isTransitionInFlight,
                  settledSource,
                  exactObservedScene,
                  exactIdentity,
                  exactObjectGraph,
                  floatingRole,
                  leaseStable,
                  (long)context.surfaceLease.owner,
                  (long)context.surfaceLease.targetOwner,
                  (long)context.surfaceLease.transferPhase,
                  (unsigned long)context.surfaceLease.generation,
                  authoritativeOwnerLoss);
        }
        if (!authoritativeOwnerLoss) {
            if (candidateDiagnostics.count < 2) {
                [candidateDiagnostics addObject:@{
                    @"bundleIdentifier": context.bundleIdentifier ?: @"",
                    @"exactObjectGraph": @(exactObjectGraph),
                    @"floatingRole": @(floatingRole),
                    @"presenterSceneExact": @(presenterSceneExact),
                    @"ownerSceneConsistent": @(ownerSceneConsistent),
                    @"shadowPreviousSceneConsistent":
                        @(shadowPreviousSceneConsistent),
                    @"exactIdentity": @(exactIdentity),
                    @"leaseStable": @(leaseStable),
                    @"sessionPresenterMatchesOld":
                        @(sessionPresenter == oldPresenter)
                }];
            }
            continue;
        }
        BOOL sourceContractValid =
            [self validateFloatingContractForWorker:worker
                    expectedPresentation:record.presentation
                         requireSettled:setterShadowMode
          allowAuthoritativeSurfaceLoss:setterShadowMode
                             diagnostics:&contract
                                    error:&contractError];
        [worker recordReportEvent:
            @"external-prioritized-presenter-change-observed"
                          details:@{
            @"oldPresenterToken": oldPresenterToken,
            @"newPresenterToken": newPresenterToken,
            @"currentPresenterToken":
                observation[@"currentPresenterToken"] ?: @"",
            @"newPresenterClass":
                observation[@"newPresenterClass"] ?: @"",
            @"newPresenterIdentifier":
                observation[@"newPresenterIdentifier"] ?: @"",
            @"ownerEvidenceMode": observationMode,
            @"setterShadowSequence":
                observation[@"shadowSequence"] ?: @0,
            @"sceneToken": MFSmallWindowObjectToken(sessionScene),
            @"handleToken": MFSmallWindowObjectToken(sessionHandle),
            @"processToken": MFSmallWindowSessionProcessToken(session),
            @"typedSourceContract": contract ?: @{},
            @"sourceWasSettled": @(settledSource),
            @"sourceContractValid": @(sourceContractValid),
            @"sourceContractError":
                contractError.localizedDescription ?: @"",
            @"workspaceClassificationPerformed": @NO,
            @"authoritativeFact":
                @"exact-prioritized-presenter-changed-away-from-floating"
        }
                         terminal:NO];
        if (!setterShadowMode || sourceContractValid) {
            [self beginExternalPresenterTakeoverForWorker:worker
                                              observation:observation];
            return;
        }
        [worker recordReportEvent:
            @"setter-shadow-admission-contract-rejected"
                          details:@{
            @"typedSourceContract": contract ?: @{},
            @"sourceContractError":
                contractError.localizedDescription ?: @"",
            @"zeroMutation": @YES
        }
                         terminal:NO];
        return;
    }
    if (reportablePresenterChange) {
        NSLog(@"[MeiFlow] small-window presenter-owner-observer stage=takeover-admission-rejected reasons=(no-exact-floating-owner-match) old=%@ new=%@ newClass=%@ scene=%@ ownerScene=%@ candidates=%@",
              oldPresenterToken,
              newPresenterToken,
              observation[@"newPresenterClass"] ?: @"",
              observation[@"sceneToken"] ?: @"",
              observation[@"ownerSceneToken"] ?: @"",
              candidateDiagnostics);
    }
}

- (void)beginExternalPresenterTakeoverForWorker:
        (MFSmallWindowService *)worker
                                     observation:
        (NSDictionary<NSString *, id> *)observation {
    if (!self.isRootService || worker == nil || worker.context == nil) {
        return;
    }
    MFSmallWindowSessionContext *context = worker.context;
    NSString *bundleIdentifier = context.bundleIdentifier ?: @"";
    MFSmallWindowSessionRecord *record =
        [self.routingComponent.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
    MFSmallWindowCoordinator *coordinator = context.coordinator;
    MFSmallWindowShellPresenter *presenter = context.presenter;
    id<MFHostedSceneSession> expectedSession = coordinator.activeSession;
    id expectedScene =
        [expectedSession respondsToSelector:@selector(sceneObject)] ?
            expectedSession.sceneObject : nil;
    id expectedHandle =
        [expectedSession respondsToSelector:@selector(sceneHandleObject)] ?
            expectedSession.sceneHandleObject : nil;
    id expectedPresenter =
        [expectedSession respondsToSelector:@selector(scenePresenterObject)] ?
            expectedSession.scenePresenterObject : nil;
    MFSmallWindowRequest *expectedRequest = coordinator.activeRequest;
    NSString *expectedProcessToken =
        MFSmallWindowSessionProcessToken(expectedSession);
    if (bundleIdentifier.length == 0 || record == nil ||
        record.sessionContext != context ||
        [self.routingComponent bundleSessionForBundleIdentifier:bundleIdentifier] != worker ||
        record.coordinator != coordinator || record.presenter != presenter ||
        coordinator == nil || presenter == nil || expectedSession == nil ||
        expectedScene == nil || expectedHandle == nil ||
        expectedPresenter == nil || expectedRequest == nil ||
        expectedProcessToken.length == 0) {
        return;
    }

    BOOL sourceWasSettled = !record.isTransitionInFlight &&
        !context.isTransitionInFlight &&
        context.activeWorkspaceHandoff == nil;
    NSString *ownerEvidenceMode =
        [observation[@"observationMode"] isKindOfClass:NSString.class] ?
            observation[@"observationMode"] : @"";
    BOOL setterShadowMode = [ownerEvidenceMode isEqualToString:
        @"setter-shadow-v1"];
    id observedOldPresenter = setterShadowMode ?
        observation[@"shadowPreviousPresenterObject"] :
        observation[@"oldPresenterObject"];
    id observedNewPresenter = setterShadowMode ?
        observation[@"shadowNewPresenterObject"] :
        observation[@"newPresenterObject"];
    id observedCurrentPresenter = setterShadowMode ? nil :
        observation[@"currentPresenterObject"];
    id observedScene = observation[@"sceneObject"];
    id observedOwnerScene = observation[@"ownerSceneObject"];
    id observedPreviousScene =
        observation[@"shadowPreviousPresenterSceneObject"];
    observedOldPresenter = observedOldPresenter == NSNull.null ? nil :
        observedOldPresenter;
    observedNewPresenter = observedNewPresenter == NSNull.null ? nil :
        observedNewPresenter;
    observedCurrentPresenter =
        observedCurrentPresenter == NSNull.null ? nil :
            observedCurrentPresenter;
    observedScene = observedScene == NSNull.null ? nil : observedScene;
    observedOwnerScene = observedOwnerScene == NSNull.null ? nil :
        observedOwnerScene;
    observedPreviousScene = observedPreviousScene == NSNull.null ? nil :
        observedPreviousScene;
    NSString *expectedSceneToken = MFSmallWindowObjectToken(expectedScene);
    NSString *expectedHandleToken = MFSmallWindowObjectToken(expectedHandle);
    BOOL floatingRecordRole =
        record.presentation ==
            MFSmallWindowSessionPresentationLightweight ||
        record.presentation == MFSmallWindowSessionPresentationMini ||
        record.presentation ==
            MFSmallWindowSessionPresentationEdgeHidden;
    BOOL exactObservedPresenterChange =
        observedOldPresenter == expectedPresenter &&
        observedNewPresenter != nil &&
        (setterShadowMode ||
            observedCurrentPresenter == observedNewPresenter) &&
        observedOldPresenter != observedNewPresenter;
    BOOL exactObservedScene = observedScene == expectedScene &&
        (setterShadowMode ? observedOwnerScene == expectedScene :
            observedOwnerScene == nil || observedOwnerScene == expectedScene) &&
        (!setterShadowMode || observedPreviousScene == expectedScene);
    NSString *observedOldPresenterToken = setterShadowMode ?
        observation[@"shadowPreviousPresenterToken"] :
        observation[@"oldPresenterToken"];
    NSString *observedNewPresenterToken = setterShadowMode ?
        observation[@"shadowNewPresenterToken"] :
        observation[@"newPresenterToken"];
    BOOL exactObservedTokens =
        [observedOldPresenterToken isEqualToString:
            MFSmallWindowObjectToken(observedOldPresenter)] &&
        [observedNewPresenterToken isEqualToString:
            MFSmallWindowObjectToken(observedNewPresenter)] &&
        (setterShadowMode ||
            [observation[@"currentPresenterToken"] isEqualToString:
                MFSmallWindowObjectToken(observedCurrentPresenter)]) &&
        [observation[@"sceneToken"] isEqualToString:
            MFSmallWindowObjectToken(observedScene)] &&
        [observation[@"ownerSceneToken"] isEqualToString:
            MFSmallWindowObjectToken(observedOwnerScene)] &&
        (!setterShadowMode ||
            [observation[@"shadowPreviousPresenterSceneToken"]
                isEqualToString:
                    MFSmallWindowObjectToken(observedPreviousScene)]);
    BOOL exactSessionIdentity =
        [expectedSession.bundleIdentifier isEqualToString:bundleIdentifier] &&
        [record.sceneToken isEqualToString:expectedSceneToken] &&
        [record.handleToken isEqualToString:expectedHandleToken] &&
        [record.processToken isEqualToString:expectedProcessToken];
    BOOL exactRequestIdentity =
        [expectedRequest.bundleIdentifier isEqualToString:bundleIdentifier];
    BOOL exactFloatingLease =
        MFSmallWindowSurfaceLeaseIsValid([context surfaceLeasePointer]) &&
        context.surfaceLease.owner ==
            MFSmallWindowSurfaceOwnerMeiFlowFloating &&
        context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseIdle &&
        [context.surfaceLeaseBundleIdentifier isEqualToString:
            bundleIdentifier];
    BOOL commonObservationAuthority =
        [observation[@"originalReturned"] boolValue] &&
        [observation[@"observerOnly"] boolValue] &&
        ![observation[@"argumentsMutated"] boolValue] &&
        ![observation[@"ownerStateMutated"] boolValue] &&
        [observation[@"setterRanOnMainThread"] boolValue];
    id shadowPreviousPresenter =
        observation[@"shadowPreviousPresenterObject"];
    id shadowNewPresenter = observation[@"shadowNewPresenterObject"];
    shadowPreviousPresenter = shadowPreviousPresenter == NSNull.null ? nil :
        shadowPreviousPresenter;
    shadowNewPresenter = shadowNewPresenter == NSNull.null ? nil :
        shadowNewPresenter;
    BOOL exactSetterShadowAuthority = commonObservationAuthority &&
        setterShadowMode &&
        [observation[@"authoritativeForTakeover"] boolValue] &&
        [observation[@"mutationEligible"] boolValue] &&
        [observation[@"shadowEvidenceAuthoritative"] boolValue] &&
        [observation[@"shadowAuthorityCandidate"] boolValue] &&
        [observation[@"shadowKnownBefore"] boolValue] &&
        [observation[@"shadowContinuityValidBefore"] boolValue] &&
        [observation[@"shadowSceneObjectsExact"] boolValue] &&
        [observation[@"shadowTargetIntegrityValid"] boolValue] &&
        [observation[@"shadowInvocationContinuitySafe"] boolValue] &&
        [observation[@"shadowSequence"] unsignedIntegerValue] >= 2 &&
        shadowPreviousPresenter == observedOldPresenter &&
        shadowNewPresenter == observedNewPresenter &&
        observation[@"newPresenterObject"] == shadowNewPresenter &&
        observation[@"oldPresenterObject"] == NSNull.null &&
        observation[@"currentPresenterObject"] == NSNull.null &&
        ![observation[@"prioritizedGetterAvailable"] boolValue] &&
        ![observation[@"oldPresenterGetterSucceeded"] boolValue] &&
        ![observation[@"currentPresenterGetterSucceeded"] boolValue] &&
        ![observation[@"postCurrentMatchesArgument"] boolValue] &&
        observation[@"shadowCapabilityObject"] != nil &&
        observation[@"shadowCapabilityObject"] != NSNull.null &&
        observation[@"shadowOwnerEpochObject"] != nil &&
        observation[@"shadowOwnerEpochObject"] != NSNull.null &&
        observation[@"shadowHookTargetClassObject"] != nil &&
        observation[@"shadowHookTargetClassObject"] != NSNull.null &&
        [observation[@"shadowPreviousPresenterToken"] isEqualToString:
            MFSmallWindowObjectToken(shadowPreviousPresenter)] &&
        [observation[@"shadowNewPresenterToken"] isEqualToString:
            MFSmallWindowObjectToken(shadowNewPresenter)];
    BOOL exactGetterAuthority = commonObservationAuthority &&
        !setterShadowMode &&
        [observation[@"prioritizedGetterAvailable"] boolValue] &&
        [observation[@"oldPresenterGetterSucceeded"] boolValue] &&
        [observation[@"currentPresenterGetterSucceeded"] boolValue] &&
        [observation[@"postCurrentMatchesArgument"] boolValue];
    BOOL exactObservationAuthority =
        exactSetterShadowAuthority || exactGetterAuthority;
    NSDictionary<NSString *, id> *sourceContract = nil;
    NSError *sourceContractError = nil;
    BOOL sourceContractValid =
        [self validateFloatingContractForWorker:worker
                expectedPresentation:record.presentation
                     requireSettled:setterShadowMode
      allowAuthoritativeSurfaceLoss:setterShadowMode
                         diagnostics:&sourceContract
                                error:&sourceContractError];
    if (!floatingRecordRole || !exactObservationAuthority ||
        !exactObservedPresenterChange ||
        !exactObservedScene || !exactObservedTokens ||
        !exactSessionIdentity || !exactRequestIdentity ||
        !exactFloatingLease || !sourceContractValid) {
        [worker recordReportEvent:
            @"external-presenter-takeover-revalidation-rejected"
                          details:@{
            @"floatingRecordRole": @(floatingRecordRole),
            @"ownerEvidenceMode": ownerEvidenceMode,
            @"exactObservationAuthority": @(exactObservationAuthority),
            @"exactSetterShadowAuthority":
                @(exactSetterShadowAuthority),
            @"exactGetterAuthority": @(exactGetterAuthority),
            @"setterShadowSequence":
                observation[@"shadowSequence"] ?: @0,
            @"exactObservedPresenterChange":
                @(exactObservedPresenterChange),
            @"exactObservedScene": @(exactObservedScene),
            @"exactObservedTokens": @(exactObservedTokens),
            @"exactSessionIdentity": @(exactSessionIdentity),
            @"exactRequestIdentity": @(exactRequestIdentity),
            @"exactFloatingLease": @(exactFloatingLease),
            @"sourceContractValid": @(sourceContractValid),
            @"sourceContract": sourceContract ?: @{},
            @"sourceContractError":
                sourceContractError.localizedDescription ?: @"",
            @"expectedOldPresenterToken":
                MFSmallWindowObjectToken(expectedPresenter),
            @"observedOldPresenterToken":
                MFSmallWindowObjectToken(observedOldPresenter),
            @"observedNewPresenterToken":
                MFSmallWindowObjectToken(observedNewPresenter),
            @"observedCurrentPresenterToken":
                MFSmallWindowObjectToken(observedCurrentPresenter),
            @"expectedSceneToken": expectedSceneToken,
            @"observedSceneToken": MFSmallWindowObjectToken(observedScene),
            @"expectedHandleToken": expectedHandleToken,
            @"expectedProcessToken": expectedProcessToken,
            @"recordProcessToken": record.processToken ?: @"",
            @"failClosedWithoutMutation": @YES
        }
                         terminal:NO];
        return;
    }

    if (setterShadowMode &&
        ![[MFSceneOwnerHandoffController sharedController]
            consumeAuthoritativeShadowObservation:observation]) {
        [worker recordReportEvent:
            @"setter-shadow-aba-revalidation-rejected"
                          details:@{
            @"ownerToken": observation[@"ownerToken"] ?: @"",
            @"shadowSequence": observation[@"shadowSequence"] ?: @0,
            @"shadowOwnerEpochToken":
                observation[@"shadowOwnerEpochToken"] ?: @"",
            @"shadowCapabilityToken":
                observation[@"shadowCapabilityToken"] ?: @"",
            @"zeroBusinessMutation": @YES
        }
                         terminal:NO];
        return;
    }

    BOOL routerWasIdle = !self.admissionController.transitionInFlight;
    BOOL preemptsSameBundleRouter = self.admissionController.transitionInFlight &&
        [self.admissionController.transitionBundleIdentifier isEqualToString:
            bundleIdentifier];
    NSUInteger ownedRouterGeneration = 0;
    // Claim the exact record/context before invoking Launcher or any other
    // external Objective-C object.  A reentrant setter will now fail the
    // settled source contract even though the consumed capability is one-use.
    record.transitionInFlight = YES;
    context.transitionInFlight = YES;
    // The accepted external owner ends this window's notification intent now,
    // before asynchronous Presenter cleanup or a late activation ACK.
    [self finishNotificationRequestWithIdentifier:context.notificationRequestIdentifier
        reason:@"superseded-by-external-presenter-takeover" superseded:YES];
    if (routerWasIdle || preemptsSameBundleRouter) {
        self.admissionController.transitionInFlight = YES;
        self.admissionController.transitionBundleIdentifier = bundleIdentifier;
        self.admissionController.transitionGeneration += 1;
        self.admissionController.transitionRequiresGeneration = YES;
        ownedRouterGeneration = self.admissionController.transitionGeneration;
        [self reconcileKeyboardExternalizationStateForReason:
            @"external-presenter-transition-started"];
    }
    NSUInteger takeoverCallbackGeneration = [worker.workerComponent
        advanceCallbackGeneration];
    context.surfaceLeaseGeneration += 1;
    context.surfaceReadinessGeneration += 1;
    context.surfaceTimelineGeneration += 1;
    context.ownerResolutionGeneration += 1;
    context.underlayHandoffGeneration += 1;
    context.workspaceOpenGeneration += 1;
    context.workspaceHandoffGeneration += 1;
    context.closeOwnerGeneration += 1;
    context.ownerResolutionInFlight = NO;
    if (ownedRouterGeneration > 0) {
        [self.routingComponent.launcherController setInputSuppressedForTransition:YES];
    }

    NSUInteger takeoverSurfaceLeaseGeneration =
        context.surfaceLeaseGeneration;
    NSUInteger takeoverSurfaceReadinessGeneration =
        context.surfaceReadinessGeneration;
    NSUInteger takeoverSurfaceTimelineGeneration =
        context.surfaceTimelineGeneration;
    NSUInteger takeoverOwnerResolutionGeneration =
        context.ownerResolutionGeneration;
    NSUInteger takeoverHomeUnderlayGeneration =
        context.underlayHandoffGeneration;
    NSUInteger takeoverWorkspaceOpenGeneration =
        context.workspaceOpenGeneration;
    NSUInteger takeoverGeneration = context.workspaceHandoffGeneration;
    NSUInteger takeoverCloseOwnerGeneration = context.closeOwnerGeneration;

    [[MFSceneTaskLifecycleBridge sharedBridge]
        stopProtectingSession:expectedSession];
    NSDictionary<NSString *, id> *oldSurfaceLease =
        MFSmallWindowSurfaceLeaseSnapshot(
            [context surfaceLeasePointer], context.surfaceLeaseBundleIdentifier);
    // The hook proves only that MeiFlow's exact prioritized presenter lost
    // ownership.  It deliberately does not classify the new private owner as
    // WorkspaceFull.  Remove the obsolete Floating claim immediately and let
    // the next normal owner-resolution pass classify the surviving task.
    context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
        MFSmallWindowSurfaceOwnerNone,
        MFSmallWindowUnderlayPolicyHome
    );
    [worker recordReportEvent:@"external-presenter-takeover-detaching"
                      details:@{
        @"takeoverGeneration": @(takeoverGeneration),
        @"oldSurfaceLease": oldSurfaceLease ?: @{},
        @"newSurfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
            [context surfaceLeasePointer], context.surfaceLeaseBundleIdentifier),
        @"oldPresenterToken":
            observedOldPresenterToken ?: @"",
        @"newPresenterToken":
            observedNewPresenterToken ?: @"",
        @"currentPresenterToken":
            observation[@"currentPresenterToken"] ?: @"",
        @"workspaceFullClaimed": @NO,
        @"rollbackFloatingAllowed": @NO,
        @"shellDetachIsSynchronous": @YES,
        @"sourceWasSettled": @(sourceWasSettled),
        @"preemptedSameBundleRouter": @(preemptsSameBundleRouter),
        @"ownedRouterGeneration": @(ownedRouterGeneration)
    }
                     terminal:NO];

    __block BOOL takeoverFinalized = NO;
    __block BOOL shellDetachedVerified = NO;
    __block BOOL synchronousInputRevokedVerified = NO;
    __block BOOL emergencyDetachAttempted = NO;
    __block NSError *emergencyDetachError = nil;
    void (^completeExternalTakeover)(
        id<MFHostedSceneSession>, NSError *) = ^(
        id<MFHostedSceneSession> preservedSession,
        NSError *cleanupError
    ) {
        if (takeoverFinalized) {
            return;
        }
        takeoverFinalized = YES;
        BOOL generationMatches =
            context.callbackGeneration == takeoverCallbackGeneration &&
            context.surfaceLeaseGeneration ==
                takeoverSurfaceLeaseGeneration &&
            context.surfaceReadinessGeneration ==
                takeoverSurfaceReadinessGeneration &&
            context.surfaceTimelineGeneration ==
                takeoverSurfaceTimelineGeneration &&
            context.ownerResolutionGeneration ==
                takeoverOwnerResolutionGeneration &&
            context.underlayHandoffGeneration == takeoverHomeUnderlayGeneration &&
            context.workspaceOpenGeneration ==
                takeoverWorkspaceOpenGeneration &&
            context.workspaceHandoffGeneration == takeoverGeneration &&
            context.closeOwnerGeneration == takeoverCloseOwnerGeneration;
        BOOL mappingStillExact = generationMatches &&
            [self.routingComponent bundleSessionForBundleIdentifier:bundleIdentifier] == worker &&
            [self.routingComponent.sessionRegistry recordForBundleIdentifier:bundleIdentifier]
                == record && record.sessionContext == context;
        if (!mappingStillExact) {
            if (ownedRouterGeneration > 0 &&
                self.admissionController.transitionInFlight &&
                [self.admissionController.transitionBundleIdentifier isEqualToString:
                    bundleIdentifier] &&
                self.admissionController.transitionGeneration == ownedRouterGeneration) {
                [self finishRouterTransitionForBundleIdentifier:
                    bundleIdentifier
                                              expectedGeneration:
                    ownedRouterGeneration
                                                     reason:
                    @"external-takeover-stale-cleanup-finished"];
            }
            return;
        }

        NSString *preservedSceneToken = MFSmallWindowObjectToken(
            [preservedSession respondsToSelector:@selector(sceneObject)] ?
                preservedSession.sceneObject : nil);
        NSString *preservedHandleToken = MFSmallWindowObjectToken(
            [preservedSession respondsToSelector:@selector(sceneHandleObject)] ?
                preservedSession.sceneHandleObject : nil);
        NSString *preservedProcessToken =
            MFSmallWindowSessionProcessToken(preservedSession);
        BOOL exactTaskRetained = preservedSession == expectedSession &&
            [preservedSession.bundleIdentifier isEqualToString:
                bundleIdentifier] &&
            [preservedSceneToken isEqualToString:
                MFSmallWindowObjectToken(expectedScene)] &&
            [preservedHandleToken isEqualToString:
                MFSmallWindowObjectToken(expectedHandle)] &&
            [preservedProcessToken isEqualToString:expectedProcessToken];
        if (exactTaskRetained) {
            [self.routingComponent setRetainedBackgroundTask:preservedSession forBundleIdentifier:bundleIdentifier];
        } else {
            [self.routingComponent removeRetainedBackgroundTaskForBundleIdentifier:bundleIdentifier];
        }

        context.coordinator = nil;
        [self replacePresenter:nil inContext:context];
        context.workspaceFullRetainedSession = nil;
        context.activeWorkspaceHandoff = nil;
        context.activeHostRevealed = NO;
        context.transitionInFlight = NO;
        record.transitionInFlight = NO;
        NSError *recordRemovalError = nil;
        BOOL floatingRecordRemoved =
            [self.routingComponent.sessionRegistry removeRecord:record
                                         error:&recordRemovalError];
        record.coordinator = nil;
        record.presenter = nil;
        record.openTransaction = nil;
        record.sessionContext = nil;
        [self.routingComponent detachWorkerForBundleIdentifier:bundleIdentifier];
        if ([self.admissionController.fullscreenTargetBundleIdentifier isEqualToString:
                bundleIdentifier]) {
            self.admissionController.fullscreenTargetBundleIdentifier = nil;
        }
        [worker recordReportEvent:
            @"external-prioritized-presenter-takeover-detached"
                          details:@{
            @"takeoverGeneration": @(takeoverGeneration),
            @"exactApplicationTaskRetained": @(exactTaskRetained),
            @"expectedSessionToken":
                MFSmallWindowObjectToken(expectedSession),
            @"preservedSessionToken":
                MFSmallWindowObjectToken(preservedSession),
            @"expectedSceneToken": MFSmallWindowObjectToken(expectedScene),
            @"preservedSceneToken": preservedSceneToken,
            @"expectedHandleToken": MFSmallWindowObjectToken(expectedHandle),
            @"preservedHandleToken": preservedHandleToken,
            @"expectedProcessToken": expectedProcessToken,
            @"preservedProcessToken": preservedProcessToken,
            @"cleanupError": cleanupError.localizedDescription ?: @"",
            @"emergencyDetachError":
                emergencyDetachError.localizedDescription ?: @"",
            @"shellDetached": @(shellDetachedVerified),
            @"inputRevoked": @(synchronousInputRevokedVerified),
            @"synchronousDetachBoundarySatisfied": @(
                shellDetachedVerified &&
                synchronousInputRevokedVerified),
            @"emergencyDetachAttempted": @(emergencyDetachAttempted),
            @"floatingRecordRemoved": @(floatingRecordRemoved),
            @"recordRemovalError":
                recordRemovalError.localizedDescription ?: @"",
            @"floatingPresenterReactivated": @NO,
            @"workspaceClassificationPerformed": @NO,
            @"workspaceFullClaimed": @NO,
            @"failClosed": @YES
        }
                         terminal:YES];
        [self persistRootActiveSessionIndex];
        if (ownedRouterGeneration > 0 &&
            self.admissionController.transitionInFlight &&
            [self.admissionController.transitionBundleIdentifier isEqualToString:
                bundleIdentifier] &&
            self.admissionController.transitionGeneration == ownedRouterGeneration) {
            [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                          expectedGeneration:
                ownedRouterGeneration
                                                     reason:
                @"external-prioritized-presenter-takeover-detached"];
        } else if (!self.admissionController.transitionInFlight) {
            [self drainPendingRouterRequest];
        }
    };

    BOOL coordinatorHasFloatingState =
        coordinator.state == MFSmallWindowStateLightweight ||
        coordinator.state == MFSmallWindowStateMini ||
        coordinator.state == MFSmallWindowStateEdgeHidden;
    __block BOOL coordinatorCallReturned = NO;
    __block BOOL deferredCoordinatorCompletion = NO;
    __block id<MFHostedSceneSession> deferredPreservedSession = nil;
    __block NSError *deferredCleanupError = nil;
    void (^coordinatorCompletion)(
        id<MFHostedSceneSession>, NSError *) = ^(
        id<MFHostedSceneSession> preservedSession,
        NSError *cleanupError
    ) {
        if (!coordinatorCallReturned) {
            deferredCoordinatorCompletion = YES;
            deferredPreservedSession = preservedSession;
            deferredCleanupError = cleanupError;
            return;
        }
        completeExternalTakeover(preservedSession, cleanupError);
    };

    // This is the irreversible boundary: withdraw the exact process-global
    // Mini owner first, then let Coordinator synchronously detach and update
    // its private host bookkeeping before any asynchronous presenter release.
    [presenter relinquishMiniSystemInputOwnership];
    if (coordinatorHasFloatingState) {
        [coordinator closeAfterWorkspaceCommitWithCompletion:
            coordinatorCompletion];
        shellDetachedVerified =
            presenter.presentationMode ==
                MFSmallWindowShellPresentationModeDetached;
        synchronousInputRevokedVerified =
            presenter.inputContract == MFSmallWindowShellInputContractNone;
        if (!shellDetachedVerified) {
            emergencyDetachAttempted = YES;
            @try {
                [presenter detachHostViewForRequest:expectedRequest];
            } @catch (NSException *exception) {
                emergencyDetachError = [NSError errorWithDomain:
                    MFSmallWindowSessionRegistryErrorDomain
                                                       code:190
                                                   userInfo:@{
                    NSLocalizedDescriptionKey:
                        @"Emergency external-owner detach raised an exception.",
                    @"exceptionName": exception.name ?: @"",
                    @"exceptionReason": exception.reason ?: @""
                }];
            }
            shellDetachedVerified =
                presenter.presentationMode ==
                    MFSmallWindowShellPresentationModeDetached;
            synchronousInputRevokedVerified =
                presenter.inputContract == MFSmallWindowShellInputContractNone;
        }
    } else {
        emergencyDetachAttempted = YES;
        @try {
            [presenter detachHostViewForRequest:expectedRequest];
        } @catch (NSException *exception) {
            emergencyDetachError = [NSError errorWithDomain:
                MFSmallWindowSessionRegistryErrorDomain
                                               code:190
                                           userInfo:@{
                NSLocalizedDescriptionKey:
                    @"Emergency external-owner detach raised an exception.",
                @"exceptionName": exception.name ?: @"",
                @"exceptionReason": exception.reason ?: @""
            }];
        }
        shellDetachedVerified =
            presenter.presentationMode ==
                MFSmallWindowShellPresentationModeDetached;
        synchronousInputRevokedVerified =
            presenter.inputContract == MFSmallWindowShellInputContractNone;
    }
    [worker recordReportEvent:
        @"external-presenter-synchronous-detach-verified"
                      details:@{
        @"coordinatorHadFloatingState": @(coordinatorHasFloatingState),
        @"presentationMode":
            MFSmallWindowShellPresentationModeName(presenter.presentationMode),
        @"inputContract":
            MFSmallWindowShellInputContractName(presenter.inputContract),
        @"shellDetached": @(shellDetachedVerified),
        @"inputRevoked": @(synchronousInputRevokedVerified),
        @"emergencyDetachAttempted": @(emergencyDetachAttempted),
        @"emergencyDetachError":
            emergencyDetachError.localizedDescription ?: @"",
        @"unknownExternalOwnerClassified": @NO,
        @"failClosed": @YES
    }
                     terminal:NO];
    coordinatorCallReturned = YES;
    if (coordinatorHasFloatingState && deferredCoordinatorCompletion) {
        completeExternalTakeover(deferredPreservedSession,
                                 deferredCleanupError);
    } else if (!coordinatorHasFloatingState) {
        completeExternalTakeover(expectedSession, emergencyDetachError);
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                  (int64_t)(2.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (takeoverFinalized) {
            return;
        }
        NSError *timeoutError = [NSError errorWithDomain:
            MFSmallWindowSessionRegistryErrorDomain
                                                   code:191
                                               userInfo:@{
            NSLocalizedDescriptionKey:
                @"External presenter cleanup exceeded its bounded deadline."
        }];
        [worker recordReportEvent:@"external-presenter-cleanup-timeout"
                          details:@{
            @"takeoverGeneration": @(takeoverGeneration),
            @"deadlineSeconds": @2.0,
            @"shellAlreadyDetached": @(shellDetachedVerified),
            @"inputAlreadyRevoked": @(
                synchronousInputRevokedVerified)
        }
                         terminal:NO];
        completeExternalTakeover(expectedSession, timeoutError);
    });
}
