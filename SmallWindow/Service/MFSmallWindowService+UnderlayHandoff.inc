- (NSDictionary<NSString *, id> *)bootstrapUnderlaySnapshot {
    MFSmallWindowSessionContext *context = self.context;
    return @{
        @"kind": @(context.bootstrapUnderlayKind),
        @"bundleIdentifier":
            context.bootstrapUnderlayBundleIdentifier ?: @"",
        @"sceneToken": MFSmallWindowObjectToken(
            context.bootstrapUnderlayScene),
        @"handleToken": MFSmallWindowObjectToken(
            context.bootstrapUnderlayHandle),
        @"processToken": MFSmallWindowObjectToken(
            context.bootstrapUnderlayClientProcess),
        @"identity": context.bootstrapUnderlayIdentity ?: @{},
        @"restoreIssued": @(context.bootstrapUnderlayRestoreIssued),
        @"competingOwnerObserved": @(
            context.bootstrapUnderlayCompetingOwnerObserved),
        @"competingOwnerBundleIdentifier":
            context.bootstrapUnderlayCompetingOwnerBundleIdentifier ?: @"",
        @"workspaceIssuanceGate": @{
            @"present": @(context.underlayWorkspaceIssuanceGate != nil),
            @"generation": @(
                context.underlayWorkspaceIssuanceGate.generation),
            @"issuanceBegan": @(
                context.underlayWorkspaceIssuanceGate.issuanceBegan),
            @"cancelled": @(
                context.underlayWorkspaceIssuanceGate.cancelled)
        },
        @"generation": @(context.underlayHandoffGeneration)
    };
}

- (void)clearBootstrapUnderlayWithReason:(NSString *)reason {
    MFSmallWindowSessionContext *context = self.context;
    BOOL hadUnderlay = context.bootstrapUnderlayKind !=
            MFSmallWindowBootstrapUnderlayKindUnresolved ||
        context.bootstrapUnderlayBundleIdentifier.length > 0 ||
        context.bootstrapUnderlayScene != nil ||
        context.bootstrapUnderlayHandle != nil ||
        context.bootstrapUnderlayClientProcess != nil;
    NSDictionary<NSString *, id> *previous = hadUnderlay ?
        [self bootstrapUnderlaySnapshot] : @{};
    [context.underlayWorkspaceIssuanceGate cancelBeforeIssuance];
    context.underlayWorkspaceIssuanceGate = nil;
    context.underlayHandoffGeneration += 1;
    context.bootstrapUnderlayKind =
        MFSmallWindowBootstrapUnderlayKindUnresolved;
    context.bootstrapUnderlayBundleIdentifier = @"";
    context.bootstrapUnderlayScene = nil;
    context.bootstrapUnderlayHandle = nil;
    context.bootstrapUnderlayClientProcess = nil;
    context.bootstrapUnderlayIdentity = @{};
    context.bootstrapUnderlayRestoreIssued = NO;
    context.bootstrapUnderlayCompetingOwnerObserved = NO;
    context.bootstrapUnderlayCompetingOwnerBundleIdentifier = @"";
    if (hadUnderlay && context.activeReport != nil &&
        !context.activeReportTerminal) {
        [self recordReportEvent:@"bootstrap-underlay-cleared-v186"
                        details:@{
            @"reason": reason ?: @"unknown",
            @"previous": previous,
            @"nextGeneration": @(context.underlayHandoffGeneration)
        }
                       terminal:NO];
    }
}

- (BOOL)captureBootstrapUnderlayForTargetBundleIdentifier:
        (NSString *)targetBundleIdentifier
                                           frontmostState:
        (MFFrontmostApplicationResolutionState)frontmostState
                                frontmostBundleIdentifier:
        (NSString *)frontmostBundleIdentifier
                                                   details:
        (NSDictionary<NSString *, id> **)details {
    NSAssert(NSThread.isMainThread,
             @"Bootstrap underlay capture must run on the main thread.");
    [self clearBootstrapUnderlayWithReason:@"new-open-request"];
    frontmostBundleIdentifier = frontmostBundleIdentifier ?: @"";
    BOOL frontmostIsApplication = frontmostState ==
            MFFrontmostApplicationResolutionStateApplication &&
        frontmostBundleIdentifier.length > 0 &&
        ![frontmostBundleIdentifier isEqualToString:
            targetBundleIdentifier];
    BOOL frontmostIsTarget = frontmostState ==
            MFFrontmostApplicationResolutionStateApplication &&
        [frontmostBundleIdentifier isEqualToString:
            targetBundleIdentifier];

    id underlayScene = nil;
    id underlayHandle = nil;
    id underlayClientProcess = nil;
    NSDictionary<NSString *, id> *identity = nil;
    BOOL applicationIdentityComplete = frontmostIsApplication &&
        MFResolveUniqueApplicationSceneIdentity(
            frontmostBundleIdentifier,
            &underlayScene,
            &underlayHandle,
            &underlayClientProcess,
            &identity
        );
    MFSmallWindowBootstrapUnderlayKind kind =
        MFSmallWindowResolveBootstrapUnderlayKind(
            (MFSmallWindowBootstrapUnderlayClassificationInputs){
                .frontmostResolved = frontmostState !=
                    MFFrontmostApplicationResolutionStateUnresolved,
                .frontmostIsHome = frontmostState ==
                    MFFrontmostApplicationResolutionStateHome,
                .frontmostIsApplication = frontmostIsApplication,
                .frontmostIsTarget = frontmostIsTarget,
                .applicationIdentityComplete =
                    applicationIdentityComplete
            });
    BOOL captured = kind !=
        MFSmallWindowBootstrapUnderlayKindUnresolved;
    if (captured) {
        self.context.bootstrapUnderlayKind = kind;
        self.context.bootstrapUnderlayBundleIdentifier =
            kind == MFSmallWindowBootstrapUnderlayKindHome ?
                @"com.apple.springboard" : frontmostBundleIdentifier;
        self.context.bootstrapUnderlayScene =
            kind == MFSmallWindowBootstrapUnderlayKindApplication ?
                underlayScene : nil;
        self.context.bootstrapUnderlayHandle =
            kind == MFSmallWindowBootstrapUnderlayKindApplication ?
                underlayHandle : nil;
        self.context.bootstrapUnderlayClientProcess =
            kind == MFSmallWindowBootstrapUnderlayKindApplication ?
                underlayClientProcess : nil;
        self.context.bootstrapUnderlayIdentity = identity ?: @{};
        self.context.bootstrapUnderlayRestoreIssued = NO;
        self.context.activeRequestWorkspaceSourceBundleIdentifier =
            self.context.bootstrapUnderlayBundleIdentifier;
    }
    NSDictionary<NSString *, id> *snapshot = @{
        @"captured": @(captured),
        @"frontmostState": @(frontmostState),
        @"frontmostBundleIdentifier": frontmostBundleIdentifier,
        @"targetBundleIdentifier": targetBundleIdentifier ?: @"",
        @"applicationIdentityComplete": @(
            applicationIdentityComplete),
        @"identity": identity ?: @{},
        @"underlay": [self bootstrapUnderlaySnapshot]
    };
    if (details != NULL) {
        *details = snapshot;
    }
    [self recordReportEvent:(captured ?
        @"bootstrap-underlay-captured-v186" :
        @"bootstrap-underlay-capture-rejected-v186")
                    details:snapshot
                   terminal:NO];
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=%@ target=%@ underlay=%@ kind=%ld scene=%@ handle=%@ process=%@ exactApplicationIdentity=%d ownerMutation=0 businessMutation=request-scoped-underlay-capture",
          captured ? @"bootstrap-underlay-captured-v186" :
              @"bootstrap-underlay-capture-rejected-v186",
          targetBundleIdentifier ?: @"",
          self.context.bootstrapUnderlayBundleIdentifier ?: @"",
          (long)kind,
          MFSmallWindowObjectToken(underlayScene),
          MFSmallWindowObjectToken(underlayHandle),
          MFSmallWindowObjectToken(underlayClientProcess),
          applicationIdentityComplete);
    return captured;
}

- (BOOL)isExpectedBootstrapUnderlayAuthoritativeForFrontmostState:
        (MFFrontmostApplicationResolutionState)frontmostState
                                                  bundleIdentifier:
        (NSString *)frontmostBundleIdentifier
                                                             details:
        (NSDictionary<NSString *, id> **)details {
    MFSmallWindowSessionContext *context = self.context;
    frontmostBundleIdentifier = frontmostBundleIdentifier ?: @"";
    BOOL bundleMatches = NO;
    BOOL identityComplete = NO;
    BOOL identityExact = NO;
    NSDictionary<NSString *, id> *identity = nil;
    if (context.bootstrapUnderlayKind ==
            MFSmallWindowBootstrapUnderlayKindHome) {
        bundleMatches = frontmostState ==
            MFFrontmostApplicationResolutionStateHome;
        identityComplete = bundleMatches;
        identityExact = bundleMatches;
    } else if (context.bootstrapUnderlayKind ==
            MFSmallWindowBootstrapUnderlayKindApplication) {
        bundleMatches = frontmostState ==
                MFFrontmostApplicationResolutionStateApplication &&
            [frontmostBundleIdentifier isEqualToString:
                context.bootstrapUnderlayBundleIdentifier];
        id scene = nil;
        id handle = nil;
        id clientProcess = nil;
        if (bundleMatches) {
            identityComplete = MFResolveUniqueApplicationSceneIdentity(
                context.bootstrapUnderlayBundleIdentifier,
                &scene,
                &handle,
                &clientProcess,
                &identity
            );
            identityExact = identityComplete &&
                scene == context.bootstrapUnderlayScene &&
                handle == context.bootstrapUnderlayHandle &&
                clientProcess == context.bootstrapUnderlayClientProcess;
        }
    }
    BOOL authoritative = bundleMatches && identityComplete && identityExact;
    if (details != NULL) {
        *details = @{
            @"authoritative": @(authoritative),
            @"frontmostState": @(frontmostState),
            @"frontmostBundleIdentifier": frontmostBundleIdentifier,
            @"bundleMatches": @(bundleMatches),
            @"identityComplete": @(identityComplete),
            @"identityExact": @(identityExact),
            @"identity": identity ?: @{},
            @"expected": [self bootstrapUnderlaySnapshot]
        };
    }
    return authoritative;
}

- (BOOL)abortBootstrapUnderlayForBundleIdentifier:
        (NSString *)bundleIdentifier
                                               reason:(NSString *)reason
                                              details:
        (NSDictionary<NSString *, id> *)details {
    if (!self.context.activeOpenUsesBootstrapHandoff) {
        return NO;
    }
    BOOL underlayIssuanceCancelled =
        [self.context.underlayWorkspaceIssuanceGate
            cancelBeforeIssuance];
    if (underlayIssuanceCancelled) {
        self.context.underlayWorkspaceIssuanceGate = nil;
        self.context.bootstrapUnderlayRestoreIssued = NO;
    }
    self.context.underlayHandoffGeneration += 1;
    NSMutableDictionary<NSString *, id> *abortDetails =
        [details mutableCopy] ?: [NSMutableDictionary dictionary];
    abortDetails[@"reason"] = reason ?: @"unknown";
    abortDetails[@"expectedUnderlay"] =
        [self bootstrapUnderlaySnapshot];
    abortDetails[@"coordinatorPresent"] = @(
        self.context.coordinator != nil);
    abortDetails[@"surfaceLease"] = MFSmallWindowSurfaceLeaseSnapshot(
        [self.context surfaceLeasePointer],
        self.context.surfaceLeaseBundleIdentifier);
    [self recordReportEvent:
        @"bootstrap-underlay-unexpected-owner-abort-v186"
                    details:[abortDetails copy]
                   terminal:NO];
    [self recordReportEvent:@"bootstrap-home-post-target-abort-v185"
                    details:[abortDetails copy]
                   terminal:NO];
    if (self.context.coordinator != nil) {
        [self abortFloatingOpenForCoordinator:self.context.coordinator
                             bundleIdentifier:bundleIdentifier
                                        reason:reason ?: @"unknown"
                                       details:[abortDetails copy]
                             restoreFullscreen:NO];
    } else {
        [self failBootstrapHandoffForBundleIdentifier:bundleIdentifier
                                                 reason:reason ?: @"unknown"
                                                details:[abortDetails copy]];
    }
    return YES;
}

- (void)requestExpectedBootstrapUnderlayForBundleIdentifier:
        (NSString *)bundleIdentifier
                                               completion:
        (void (^)(BOOL issued,
                  NSDictionary<NSString *, id> *details))completion {
    MFSmallWindowSessionContext *context = self.context;
    MFSmallWindowBootstrapUnderlayKind kind =
        context.bootstrapUnderlayKind;
    NSString *expectedBundle =
        context.bootstrapUnderlayBundleIdentifier ?: @"";
    if (kind == MFSmallWindowBootstrapUnderlayKindHome) {
        context.bootstrapUnderlayRestoreIssued = YES;
        context.underlayWorkspaceIssuanceGate = nil;
        NSDictionary<NSString *, id> *homeDetails = nil;
        // SpringBoard is already animating Home from the user's own gesture;
        // a second, non-animated Home request would snap that animation.
        BOOL continuedHome = [MFHomeGestureContinuation
            continuedToHomeForBundleIdentifier:bundleIdentifier within:1.5];
        if (continuedHome) homeDetails = @{@"route": @"system-home-gesture-continued-v358"};
        // A landscape App's card (the Home gesture was not in flight, so the
        // pipeline asks for Home itself) rides SpringBoard's animated switcher
        // transition: an instant Home turns the display with the bare rotation
        // animation, whose uncovered corners flash black.
        BOOL landscapeSource = context.interactiveShrink.sourceCaptured &&
            fabs(context.interactiveShrink.sourceRotation) > 0.1;
        BOOL issued = continuedHome ? YES : context.interactiveShrink.sourceCaptured
            ? MFReturnToHomeScreenForLiveHandoffAnimated(landscapeSource, &homeDetails)
            : MFReturnToHomeScreenWithCompletion(nil, &homeDetails);
        NSDictionary<NSString *, id> *result = @{
            @"route": @"home",
            @"issued": @(issued),
            @"targetBundleIdentifier": bundleIdentifier ?: @"",
            @"underlay": [self bootstrapUnderlaySnapshot],
            @"systemDetails": homeDetails ?: @{}
        };
        [self recordReportEvent:
            @"bootstrap-underlay-restore-requested-v186"
                        details:result
                       terminal:NO];
        if (completion != nil) completion(issued, result);
        return;
    }
    if (kind != MFSmallWindowBootstrapUnderlayKindApplication ||
        expectedBundle.length == 0) {
        context.bootstrapUnderlayRestoreIssued = YES;
        NSDictionary<NSString *, id> *result = @{
            @"route": @"unresolved",
            @"issued": @NO,
            @"targetBundleIdentifier": bundleIdentifier ?: @"",
            @"underlay": [self bootstrapUnderlaySnapshot]
        };
        [self recordReportEvent:
            @"bootstrap-underlay-restore-requested-v186"
                        details:result
                       terminal:NO];
        if (completion != nil) completion(NO, result);
        return;
    }
    if (context.bootstrapUnderlayRestoreIssued &&
        context.underlayWorkspaceIssuanceGate != nil) {
        NSDictionary<NSString *, id> *pending = @{
            @"route": @"application-already-pending",
            @"issued": @YES,
            @"targetBundleIdentifier": bundleIdentifier ?: @"",
            @"expectedUnderlayBundleIdentifier": expectedBundle,
            @"underlay": [self bootstrapUnderlaySnapshot]
        };
        if (completion != nil) completion(YES, pending);
        return;
    }
    context.bootstrapUnderlayRestoreIssued = YES;
    NSUInteger generation = context.underlayHandoffGeneration;
    NSString *issuanceIdentifier = [NSString stringWithFormat:
        @"underlay:%@:%lu",
        expectedBundle,
        (unsigned long)generation];
    MFSmallWindowWorkspaceIssuanceGate *issuanceGate =
        [[MFSmallWindowWorkspaceIssuanceGate alloc]
            initWithGeneration:generation
            reservationIdentifier:issuanceIdentifier];
    context.underlayWorkspaceIssuanceGate = issuanceGate;
    dispatch_async(context.workspaceOpenQueue, ^{
        if (![issuanceGate beginIssuance]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                MFVerboseLog(@"[MeiFlow] small-window evidence stage=bootstrap-underlay-workspace-launch-skipped-v186 target=%@ underlay=%@ generation=%lu cancelledBeforeIssuance=%d systemWorkspaceInvoked=0 businessMutation=0",
                      bundleIdentifier ?: @"",
                      expectedBundle,
                      (unsigned long)generation,
                      issuanceGate.cancelled);
            });
            return;
        }
        BOOL issued = MFOpenApplicationWithSystemWorkspace(expectedBundle);
        dispatch_async(dispatch_get_main_queue(), ^{
            BOOL generationCurrent =
                context.underlayHandoffGeneration == generation &&
                context.underlayWorkspaceIssuanceGate == issuanceGate;
            if (context.underlayWorkspaceIssuanceGate == issuanceGate) {
                context.underlayWorkspaceIssuanceGate = nil;
            }
            if (!generationCurrent) {
                MFVerboseLog(@"[MeiFlow] small-window evidence stage=bootstrap-underlay-workspace-launch-return-ignored-v186 target=%@ underlay=%@ generation=%lu issued=%d businessMutation=0",
                      bundleIdentifier ?: @"",
                      expectedBundle,
                      (unsigned long)generation,
                      issued);
                return;
            }
            NSDictionary<NSString *, id> *result = @{
                @"route": @"application",
                @"issued": @(issued),
                @"generationCurrent": @(generationCurrent),
                @"targetBundleIdentifier": bundleIdentifier ?: @"",
                @"expectedUnderlayBundleIdentifier": expectedBundle,
                @"underlay": [self bootstrapUnderlaySnapshot]
            };
            [self recordReportEvent:
                @"bootstrap-underlay-restore-requested-v186"
                            details:result
                           terminal:NO];
            if (completion != nil) {
                completion(issued, result);
            }
        });
    });
}

- (void)beginBootstrapUnderlayRestorationForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                   fromSource:
        (MFSmallWindowRequestSource)source {
    MFSmallWindowSessionContext *context = self.context;
    if (context.bootstrapUnderlayKind ==
            MFSmallWindowBootstrapUnderlayKindUnresolved &&
        context.activeRequestStartedFromTargetFullscreen) {
        context.bootstrapUnderlayKind =
            MFSmallWindowBootstrapUnderlayKindHome;
        context.bootstrapUnderlayBundleIdentifier =
            @"com.apple.springboard";
    }
    NSString *frontmostBundleIdentifier = @"";
    NSDictionary<NSString *, id> *frontmostDetails = nil;
    MFFrontmostApplicationResolutionState frontmostState =
        MFResolveFrontmostApplication(
            &frontmostBundleIdentifier, &frontmostDetails);
    frontmostBundleIdentifier = frontmostBundleIdentifier ?: @"";
    BOOL frontmostIsTarget = frontmostState ==
            MFFrontmostApplicationResolutionStateApplication &&
        [frontmostBundleIdentifier isEqualToString:bundleIdentifier];
    BOOL frontmostIsExpectedApplication = frontmostState ==
            MFFrontmostApplicationResolutionStateApplication &&
        context.bootstrapUnderlayKind ==
            MFSmallWindowBootstrapUnderlayKindApplication &&
        [frontmostBundleIdentifier isEqualToString:
            context.bootstrapUnderlayBundleIdentifier];
    MFSmallWindowBootstrapUnderlayDisposition disposition =
        MFSmallWindowResolveBootstrapUnderlayDisposition(
            (MFSmallWindowBootstrapUnderlayDispositionInputs){
                .expectedKind = context.bootstrapUnderlayKind,
                .frontmostResolved = frontmostState !=
                    MFFrontmostApplicationResolutionStateUnresolved,
                .frontmostIsHome = frontmostState ==
                    MFFrontmostApplicationResolutionStateHome,
                .frontmostIsTarget = frontmostIsTarget,
                .frontmostIsExpectedApplication =
                    frontmostIsExpectedApplication
            });
    if (disposition ==
            MFSmallWindowBootstrapUnderlayPreserveCurrentOwner) {
        NSDictionary<NSString *, id> *authority = @{
            @"frontmostBundleIdentifier": frontmostBundleIdentifier,
            @"frontmostState": @(frontmostState),
            @"frontmostResolution": frontmostDetails ?: @{},
            @"expectedUnderlay": [self bootstrapUnderlaySnapshot]
        };
        if ([self abortBootstrapUnderlayForBundleIdentifier:
                bundleIdentifier
                                                       reason:
                @"bootstrap-underlay-authority-not-target-or-expected-v186"
                                                      details:authority]) {
            return;
        }
        [self abortFloatingOpenForCoordinator:context.coordinator
                             bundleIdentifier:bundleIdentifier
                                        reason:
            @"bootstrap-underlay-authority-not-target-or-expected-v186"
                                       details:authority
                             restoreFullscreen:
            context.activeRequestStartedFromTargetFullscreen];
        return;
    }

    id scene = nil;
    id handle = nil;
    id clientProcess = nil;
    NSDictionary<NSString *, id> *identity = nil;
    BOOL identityComplete = MFResolveUniqueApplicationSceneIdentity(
        bundleIdentifier,
        &scene,
        &handle,
        &clientProcess,
        &identity
    );
    if (!identityComplete) {
        NSDictionary<NSString *, id> *failure = @{
            @"targetIdentity": identity ?: @{},
            @"expectedUnderlay": [self bootstrapUnderlaySnapshot]
        };
        if ([self abortBootstrapUnderlayForBundleIdentifier:
                bundleIdentifier
                                                       reason:
                @"bootstrap-underlay-target-identity-rejected-v186"
                                                      details:failure]) {
            return;
        }
        [self abortFloatingOpenForCoordinator:context.coordinator
                             bundleIdentifier:bundleIdentifier
                                        reason:
            @"bootstrap-underlay-target-identity-rejected-v186"
                                       details:failure
                             restoreFullscreen:
            context.activeRequestStartedFromTargetFullscreen];
        return;
    }
    context.expectedDemotionScene = scene;
    context.expectedDemotionHandle = handle;
    context.expectedDemotionClientProcess = clientProcess;
    context.underlayHandoffGeneration += 1;
    NSUInteger generation = context.underlayHandoffGeneration;
    [self recordReportEvent:@"bootstrap-underlay-restoration-prepared-v186"
                    details:@{
        @"targetIdentity": identity ?: @{},
        @"expectedUnderlay": [self bootstrapUnderlaySnapshot],
        @"disposition": @(disposition),
        @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
            [context surfaceLeasePointer],
            context.surfaceLeaseBundleIdentifier)
    }
                   terminal:NO];

    if (disposition ==
            MFSmallWindowBootstrapUnderlayAlreadyAuthoritative) {
        [self pollBootstrapUnderlayRestorationForBundleIdentifier:
                bundleIdentifier
                                                      fromSource:source
                                                      generation:generation
                                                       pollIndex:0
                                              consecutiveSamples:0];
        return;
    }
    __weak typeof(self) weakSelf = self;
    [self requestExpectedBootstrapUnderlayForBundleIdentifier:
            bundleIdentifier
                                               completion:
        ^(BOOL issued, NSDictionary<NSString *, id> *requestDetails) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil ||
            self.context.underlayHandoffGeneration != generation) {
            return;
        }
        if (!issued) {
            NSDictionary<NSString *, id> *failure = @{
                @"request": requestDetails ?: @{},
                @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                    [self.context surfaceLeasePointer],
                    self.context.surfaceLeaseBundleIdentifier)
            };
            if ([self abortBootstrapUnderlayForBundleIdentifier:
                    bundleIdentifier
                                                           reason:
                    @"bootstrap-underlay-restore-request-rejected-v186"
                                                          details:failure]) {
                return;
            }
            [self abortFloatingOpenForCoordinator:self.context.coordinator
                                 bundleIdentifier:bundleIdentifier
                                            reason:
                @"bootstrap-underlay-restore-request-rejected-v186"
                                           details:failure
                                 restoreFullscreen:
                self.context.activeRequestStartedFromTargetFullscreen];
            return;
        }
    }];
    [self pollBootstrapUnderlayRestorationForBundleIdentifier:
            bundleIdentifier
                                                  fromSource:source
                                                  generation:generation
                                                   pollIndex:0
                                          consecutiveSamples:0];
}

- (void)pollBootstrapUnderlayRestorationForBundleIdentifier:
        (NSString *)bundleIdentifier
                                              fromSource:
        (MFSmallWindowRequestSource)source
                                              generation:(NSUInteger)generation
                                               pollIndex:(NSUInteger)pollIndex
                                      consecutiveSamples:
        (NSUInteger)consecutiveSamples {
    MFSmallWindowSessionContext *context = self.context;
    BOOL makeBeforeBreak = context.activeOpenUsesSceneSurfaceHandoff;
    BOOL transferCanObserveRelease = makeBeforeBreak ?
        (context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhasePrepared ||
         context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseTargetAcquired) :
        context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhasePrepared;
    if (context.underlayHandoffGeneration != generation ||
        !transferCanObserveRelease) {
        return;
    }
    if (context.bootstrapUnderlayCompetingOwnerObserved) {
        NSDictionary<NSString *, id> *competing = @{
            @"competingOwnerBundleIdentifier":
                context.bootstrapUnderlayCompetingOwnerBundleIdentifier ?: @"",
            @"expectedUnderlay": [self bootstrapUnderlaySnapshot]
        };
        if (![self abortBootstrapUnderlayForBundleIdentifier:
                bundleIdentifier
                                                       reason:
                @"bootstrap-underlay-sticky-competing-owner-v186"
                                                      details:competing]) {
            [self abortFloatingOpenForCoordinator:context.coordinator
                                 bundleIdentifier:bundleIdentifier
                                            reason:
                @"bootstrap-underlay-sticky-competing-owner-v186"
                                           details:competing
                                 restoreFullscreen:
                context.activeRequestStartedFromTargetFullscreen];
        }
        return;
    }

    id scene = nil;
    id handle = nil;
    id clientProcess = nil;
    NSDictionary<NSString *, id> *identity = nil;
    BOOL unique = MFResolveUniqueApplicationSceneIdentity(
        bundleIdentifier,
        &scene,
        &handle,
        &clientProcess,
        &identity
    );
    NSDictionary<NSString *, id> *lifecycle =
        MFApplicationSceneLifecycleSnapshot(scene) ?: @{};
    NSString *frontmostBundleIdentifier = @"";
    NSDictionary<NSString *, id> *frontmostDetails = nil;
    MFFrontmostApplicationResolutionState frontmostState =
        MFResolveFrontmostApplication(
            &frontmostBundleIdentifier, &frontmostDetails);
    frontmostBundleIdentifier = frontmostBundleIdentifier ?: @"";
    BOOL exactTargetIdentity = unique &&
        scene == context.expectedDemotionScene &&
        handle == context.expectedDemotionHandle &&
        clientProcess == context.expectedDemotionClientProcess;
    NSDictionary<NSString *, id> *underlayAuthority = nil;
    BOOL expectedUnderlayAuthoritative =
        [self isExpectedBootstrapUnderlayAuthoritativeForFrontmostState:
                frontmostState
                                                  bundleIdentifier:
                frontmostBundleIdentifier
                                                             details:
                &underlayAuthority];
    BOOL underlayIdentityDrift = context.bootstrapUnderlayKind ==
            MFSmallWindowBootstrapUnderlayKindApplication &&
        [underlayAuthority[@"bundleMatches"] boolValue] &&
        [underlayAuthority[@"identityComplete"] boolValue] &&
        ![underlayAuthority[@"identityExact"] boolValue];
    if (underlayIdentityDrift) {
        [self recordReportEvent:
            @"bootstrap-underlay-identity-drift-v186"
                        details:underlayAuthority ?: @{}
                       terminal:NO];
        if (![self abortBootstrapUnderlayForBundleIdentifier:
                bundleIdentifier
                                                       reason:
                @"bootstrap-underlay-identity-drift-v186"
                                                      details:
                underlayAuthority ?: @{}]) {
            [self abortFloatingOpenForCoordinator:context.coordinator
                                 bundleIdentifier:bundleIdentifier
                                            reason:
                @"bootstrap-underlay-identity-drift-v186"
                                           details:
                underlayAuthority ?: @{}
                                 restoreFullscreen:
                context.activeRequestStartedFromTargetFullscreen];
        }
        return;
    }
    BOOL frontmostIsTarget = frontmostState ==
            MFFrontmostApplicationResolutionStateApplication &&
        [frontmostBundleIdentifier isEqualToString:bundleIdentifier];
    BOOL frontmostIsThirdApplication = frontmostState ==
            MFFrontmostApplicationResolutionStateApplication &&
        !frontmostIsTarget &&
        ![frontmostBundleIdentifier isEqualToString:
            context.bootstrapUnderlayBundleIdentifier];
    BOOL unexpectedHome = context.bootstrapUnderlayKind ==
            MFSmallWindowBootstrapUnderlayKindApplication &&
        frontmostState == MFFrontmostApplicationResolutionStateHome;
    if (frontmostIsThirdApplication || unexpectedHome) {
        NSDictionary<NSString *, id> *unexpected = @{
            @"frontmostBundleIdentifier": frontmostBundleIdentifier,
            @"frontmostState": @(frontmostState),
            @"frontmostResolution": frontmostDetails ?: @{},
            @"expectedUnderlay": [self bootstrapUnderlaySnapshot]
        };
        if (![self abortBootstrapUnderlayForBundleIdentifier:
                bundleIdentifier
                                                       reason:
                @"bootstrap-underlay-newer-owner-observed-v186"
                                                      details:unexpected]) {
            [self abortFloatingOpenForCoordinator:context.coordinator
                                 bundleIdentifier:bundleIdentifier
                                            reason:
                @"bootstrap-underlay-newer-owner-observed-v186"
                                           details:unexpected
                                 restoreFullscreen:
                context.activeRequestStartedFromTargetFullscreen];
        }
        return;
    }

    id<MFHostedSceneSession> activeSession =
        context.coordinator.activeSession;
    BOOL exactHandoffSourceReleaseObserved = makeBeforeBreak &&
        [activeSession respondsToSelector:
            @selector(sourceOwnerReleaseObserved)] &&
        activeSession.sourceOwnerReleaseObserved;
    BOOL sourceReleaseAuthority = makeBeforeBreak ?
        exactHandoffSourceReleaseObserved :
        [lifecycle[@"workspaceFullReleased"] boolValue];
    BOOL liveDestinationCanvasReady=YES;
    if(context.interactiveShrink.sourceCaptured && expectedUnderlayAuthoritative) {
        MFOpenTimelineMark(@"underlay-reconcile");
        [context.presenter reconcileDisplayWorkspaceForReason:@"live-handoff-destination-canvas"];
        NSDictionary *canvas=[context.presenter displayWorkspaceContractDiagnosticSnapshot];
        MFOpenTimelineMark(@"underlay-reconciled");
        liveDestinationCanvasReady=[canvas[@"displayBasisStable"] boolValue] &&
            [canvas[@"presentationCanvasReady"] boolValue] &&
            (context.bootstrapUnderlayKind != MFSmallWindowBootstrapUnderlayKindHome || ![canvas[@"displayLandscape"] boolValue]);
    }
    BOOL releaseCandidate = exactTargetIdentity && liveDestinationCanvasReady &&
        expectedUnderlayAuthoritative && sourceReleaseAuthority &&
        (!makeBeforeBreak ||
         context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseTargetAcquired);
    NSUInteger nextConsecutiveSamples = releaseCandidate ?
        consecutiveSamples + 1 : 0;
    NSDictionary<NSString *, id> *sample = @{
        @"pollIndex": @(pollIndex),
        @"targetIdentity": identity ?: @{},
        @"targetLifecycle": lifecycle,
        @"targetIdentityExact": @(exactTargetIdentity),
        @"underlayAuthority": underlayAuthority ?: @{},
        @"sourceReleaseAuthority": @(sourceReleaseAuthority),
        @"sourceReleaseAuthorityRoute": makeBeforeBreak ?
            @"exact-handoff-owner-setter" :
            @"workspace-full-lifecycle",
        @"exactHandoffSourceReleaseObserved": @(
            exactHandoffSourceReleaseObserved),
        @"releaseCandidate": @(releaseCandidate),
        @"liveDestinationCanvasReady": @(liveDestinationCanvasReady),
        @"consecutiveSamples": @(nextConsecutiveSamples),
        @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
            [context surfaceLeasePointer],
            context.surfaceLeaseBundleIdentifier)
    };
    if (pollIndex == 0 || pollIndex % 10 == 0 || releaseCandidate) {
        MFOpenTimelineMark(@"underlay-report");
        [self recordReportEvent:
            @"bootstrap-underlay-authority-sample-v186"
                        details:sample
                       terminal:NO];
        MFOpenTimelineMark(@"underlay-reported");
    }
    if (nextConsecutiveSamples >= 2) {
        [self recordReportEvent:
            @"bootstrap-underlay-authoritative-v186"
                        details:sample
                       terminal:NO];
        BOOL released = MFSmallWindowSurfaceLeaseReleaseSource(
            [context surfaceLeasePointer], context.surfaceLease.generation);
        if (!released) {
            if (![self abortBootstrapUnderlayForBundleIdentifier:
                    bundleIdentifier
                                                           reason:
                    @"surface-owner-release-rejected"
                                                          details:sample]) {
                [self abortFloatingOpenForCoordinator:context.coordinator
                                     bundleIdentifier:bundleIdentifier
                                                reason:
                    @"surface-owner-release-rejected"
                                               details:sample
                                     restoreFullscreen:
                    context.activeRequestStartedFromTargetFullscreen];
            }
            return;
        }
        [context.interactiveShrink markUnderlayReady];
        MFOpenTimelineMark(@"source-owner-released");
        context.activeRequestWorkspaceSourceBundleIdentifier =
            context.bootstrapUnderlayBundleIdentifier;
        [self recordReportEvent:@"workspace-full-owner-released-for-floating"
                        details:@{
            @"sample": sample,
            @"underlay": context.bootstrapUnderlayBundleIdentifier ?: @"",
            @"sameTaskRequired": @YES
        }
                       terminal:NO];
        NSLog(@"[MeiFlow] small-window handoff stage=source-owner-released-v172 bundle=%@ scene=%@ sceneToken=%@ handleToken=%@ processToken=%@ frontmost=%@ exactIdentity=%d consecutiveSamples=%lu underlayKind=%ld underlayExact=%d",
              bundleIdentifier,
              [identity[@"sceneIdentifier"] isKindOfClass:NSString.class] ?
                  identity[@"sceneIdentifier"] : @"",
              MFSmallWindowObjectToken(scene),
              MFSmallWindowObjectToken(handle),
              MFSmallWindowObjectToken(clientProcess),
              frontmostBundleIdentifier,
              exactTargetIdentity,
              (unsigned long)nextConsecutiveSamples,
              (long)context.bootstrapUnderlayKind,
              expectedUnderlayAuthoritative);
        if (!makeBeforeBreak) {
            [context.openTransaction advanceToState:
                MFSmallWindowOpenTransactionStatePreparingPresenter
                                            atDate:[NSDate date]];
            [self continueOpeningBundleIdentifier:bundleIdentifier
                                       fromSource:source
                                  exactSceneOnly:YES];
        }
        return;
    }

    if (pollIndex + 1 >= 100) {
        NSDictionary<NSString *, id> *timeout = @{
            @"timeoutSeconds": @5.0,
            @"lastSample": sample,
            @"expectedUnderlay": [self bootstrapUnderlaySnapshot]
        };
        if ([self abortBootstrapUnderlayForBundleIdentifier:
                bundleIdentifier
                                                       reason:
                @"bootstrap-underlay-owner-release-timeout-v186"
                                                      details:timeout]) {
            return;
        }
        if (!makeBeforeBreak) {
            MFSmallWindowSurfaceLeaseReleaseSource(
                [context surfaceLeasePointer],
                context.surfaceLease.generation);
        }
        MFSmallWindowSurfaceLeaseCancelTransfer(
            [context surfaceLeasePointer], context.surfaceLease.generation);
        context.underlayHandoffGeneration += 1;
        [self finishOpenTransactionWithFailureReason:
            @"bootstrap-underlay-owner-release-timeout-v186"];
        context.expectedDemotionScene = nil;
        context.expectedDemotionHandle = nil;
        context.expectedDemotionClientProcess = nil;
        [self recordReportEvent:
            @"bootstrap-underlay-owner-release-timeout-v186"
                        details:timeout
                       terminal:YES];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(0.05 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self pollBootstrapUnderlayRestorationForBundleIdentifier:
                bundleIdentifier
                                                      fromSource:source
                                                      generation:generation
                                                       pollIndex:pollIndex + 1
                                              consecutiveSamples:
                nextConsecutiveSamples];
    });
}

- (void)restoreExpectedUnderlayAfterBootstrapFailureForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                        completion:
        (void (^)(BOOL issued,
                  NSDictionary<NSString *, id> *details))completion {
    MFSmallWindowSessionContext *context = self.context;
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    if (root.admissionController.pendingLauncherIntent != nil || root.admissionController.pendingRoleRequest != nil ||
        root.admissionController.pendingOpenRequests.count > 0 || root.admissionController.pendingCloseRequests.count > 0) {
        if (completion != nil) {
            completion(NO, @{
                @"route": @"preserve-newer-window-intent",
                @"issuanceBegan": @NO,
                @"issuanceResultKnown": @YES
            });
        }
        return;
    }
    NSString *frontmostBundleIdentifier = @"";
    NSDictionary<NSString *, id> *frontmostDetails = nil;
    MFFrontmostApplicationResolutionState state =
        MFResolveFrontmostApplication(
            &frontmostBundleIdentifier, &frontmostDetails);
    frontmostBundleIdentifier = frontmostBundleIdentifier ?: @"";
    BOOL frontmostIsTarget = state ==
            MFFrontmostApplicationResolutionStateApplication &&
        [frontmostBundleIdentifier isEqualToString:bundleIdentifier];
    BOOL frontmostIsExpectedApplication = state ==
            MFFrontmostApplicationResolutionStateApplication &&
        self.context.bootstrapUnderlayKind ==
            MFSmallWindowBootstrapUnderlayKindApplication &&
        [frontmostBundleIdentifier isEqualToString:
            self.context.bootstrapUnderlayBundleIdentifier];
    MFSmallWindowBootstrapUnderlayDisposition disposition =
        MFSmallWindowResolveBootstrapUnderlayDisposition(
            (MFSmallWindowBootstrapUnderlayDispositionInputs){
                .expectedKind = self.context.bootstrapUnderlayKind,
                .frontmostResolved = state !=
                    MFFrontmostApplicationResolutionStateUnresolved,
                .frontmostIsHome = state ==
                    MFFrontmostApplicationResolutionStateHome,
                .frontmostIsTarget = frontmostIsTarget,
                .frontmostIsExpectedApplication =
                    frontmostIsExpectedApplication
            });
    if (disposition ==
            MFSmallWindowBootstrapUnderlayAlreadyAuthoritative) {
        if (completion != nil) {
            completion(NO, @{
                @"route": @"expected-underlay-already-frontmost",
                @"underlay": [self bootstrapUnderlaySnapshot]
            });
        }
        return;
    }
    if (disposition ==
            MFSmallWindowBootstrapUnderlayPreserveCurrentOwner) {
        if (completion != nil) {
            completion(NO, @{
                @"route": @"preserve-current-owner",
                @"frontmostBundleIdentifier": frontmostBundleIdentifier,
                @"frontmostState": @(state),
                @"frontmostResolution": frontmostDetails ?: @{},
                @"underlay": [self bootstrapUnderlaySnapshot]
            });
        }
        return;
    }
    [context cancelPendingWorkspaceRestorationWithReason:
        @"bootstrap-failure-restoration-replaced"];
    NSUInteger generation = context.underlayHandoffGeneration;
    __block BOOL completed = NO;
    [self requestExpectedBootstrapUnderlayForBundleIdentifier:bundleIdentifier
        completion:^(BOOL issued, NSDictionary<NSString *, id> *details) {
        if (completed || self.context != context ||
            context.underlayHandoffGeneration != generation) {
            return;
        }
        completed = YES;
        context.pendingWorkspaceRestorationGate = nil;
        context.pendingWorkspaceRestorationCancellation = nil;
        if (completion != nil) completion(issued, details);
    }];
    MFSmallWindowWorkspaceIssuanceGate *gate =
        context.underlayWorkspaceIssuanceGate;
    if (completed || gate == nil) {
        return;
    }
    // Only failure restoration is optional. The existing normal Bootstrap
    // owner-handoff path retains its own gate and completion contract.
    context.pendingWorkspaceRestorationGate = gate;
    __weak typeof(self) weakSelf = self;
    __weak MFSmallWindowSessionContext *weakContext = context;
    context.pendingWorkspaceRestorationCancellation =
        ^(BOOL issuanceBegan, NSString *reason) {
        MFSmallWindowService *owner = weakSelf;
        MFSmallWindowSessionContext *ownerContext = weakContext;
        if (completed || owner == nil || owner.context != ownerContext ||
            ownerContext.underlayHandoffGeneration != generation) {
            return;
        }
        completed = YES;
        if (ownerContext.underlayWorkspaceIssuanceGate == gate) {
            ownerContext.underlayWorkspaceIssuanceGate = nil;
            if (!issuanceBegan) ownerContext.bootstrapUnderlayRestoreIssued = NO;
        }
        if (completion != nil) {
            completion(NO, @{
                @"route": @"bootstrap-failure-restoration-cancelled",
                @"reason": reason,
                @"issuanceBegan": @(issuanceBegan),
                @"issuanceResultKnown": @(!issuanceBegan),
                @"reportedReturnIsOwnerCompletion": @NO
            });
        }
    };
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (context.pendingWorkspaceRestorationGate == gate) {
            [context cancelPendingWorkspaceRestorationWithReason:
                @"workspace-open-call-deadline-exceeded"];
        }
    });
}
