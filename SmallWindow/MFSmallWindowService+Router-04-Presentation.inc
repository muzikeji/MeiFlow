- (BOOL)validateCallbackContext:(MFSmallWindowSessionContext *)context
                     generation:(NSUInteger)generation
                    coordinator:(MFSmallWindowCoordinator *)coordinator {
    if (self == nil || self.routerMode || context == nil ||
        self.context != context ||
        ![context matchesBundleIdentifier:context.bundleIdentifier] ||
        context.callbackGeneration != generation ||
        context.coordinator != coordinator) {
        return NO;
    }
    MFSmallWindowSessionRecord *record =
        [self.router.sessionRegistry recordForBundleIdentifier:
            context.bundleIdentifier];
    NSString *activeBundleIdentifier = coordinator.activeRequest.bundleIdentifier;
    return record != nil && record.sessionContext == context &&
        record.operationGeneration == generation &&
        (activeBundleIdentifier.length == 0 ||
         [activeBundleIdentifier isEqualToString:context.bundleIdentifier]) &&
        self.router.workersByBundle[context.bundleIdentifier] == self;
}

- (void)minimizeActiveWindow {
    if (self.context.coordinator.state != MFSmallWindowStateLightweight) {
        return;
    }
    NSDictionary<NSString *, id> *sourceContract = nil;
    NSError *sourceContractError = nil;
    if (![self.router validateFloatingContractForWorker:self
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:&sourceContract
                            error:&sourceContractError]) {
        [self recordReportEvent:@"minimize-source-contract-rejected"
                        details:@{
            @"error": sourceContractError.localizedDescription ?: @"",
            @"contract": sourceContract ?: @{}
        }
                       terminal:NO];
        [self.router requestCloseWorker:self
                                 reason:@"minimize-source-contract-invalid"];
        return;
    }
    MFSmallWindowSessionRecord *interactiveRecord =
        [self.router.sessionRegistry recordForBundleIdentifier:
            self.context.bundleIdentifier];
    MFSmallWindowSessionRecord *mountedRecord =
        self.router.sessionRegistry.mountedRecord;
    if (mountedRecord != nil && mountedRecord != interactiveRecord) {
        if (self.router.routerTransitionInFlight) {
            [self recordReportEvent:@"minimize-role-exchange-rejected"
                            details:@{@"reason": @"global-transition-in-flight"}
                           terminal:NO];
            return;
        }
        self.router.routerTransitionInFlight = YES;
        self.router.routerTransitionBundleIdentifier =
            self.context.bundleIdentifier;
        self.router.routerTransitionGeneration += 1;
        self.router.routerTransitionRequiresGeneration = NO;
        [self.router reconcileKeyboardExternalizationStateForReason:
            @"minimize-role-exchange-started"];
        [self.router.launcherController setInputSuppressedForTransition:YES];
        NSError *exchangeError = nil;
        BOOL exchanged = [self.router
            exchangeInteractiveRecord:interactiveRecord
                     withMountedRecord:mountedRecord
          preserveInteractivePendingAnchor:YES
                                  error:&exchangeError];
        [self recordReportEvent:(exchanged ? @"minimize-role-exchanged" :
            @"minimize-role-exchange-failed")
                        details:@{
            @"mountedBundleIdentifier": mountedRecord.bundleIdentifier ?: @"",
            @"error": exchangeError.localizedDescription ?: @""
        }
                       terminal:NO];
        [self.router finishRouterTransitionForBundleIdentifier:
            self.context.bundleIdentifier reason:(exchanged ?
                @"minimize-role-exchanged" : @"minimize-role-exchange-failed")];
        return;
    }
    NSError *error = nil;
    if (![self.context.coordinator minimizeWithError:&error]) {
        NSLog(@"[MeiFlow] small-window action=minimize-failed error=%@", error);
        [self recordReportEvent:@"minimize-failed"
                        details:@{@"error": error.localizedDescription ?: @""}
                       terminal:NO];
    } else {
        NSDictionary<NSString *, id> *targetContract = nil;
        NSError *targetContractError = nil;
        BOOL targetStable = [self.router synchronizeRecordForWorker:self
                presentation:MFSmallWindowSessionPresentationMini] &&
            [self.router validateFloatingContractForWorker:self
                expectedPresentation:MFSmallWindowSessionPresentationMini
                     requireSettled:YES
                         diagnostics:&targetContract
                                error:&targetContractError];
        if (targetStable) {
            [self recordReportEvent:@"minimized" details:nil terminal:NO];
        } else {
            NSError *rollbackError = nil;
            BOOL presenterRolledBack = [self.context.coordinator
                restoreLightweightWithError:&rollbackError];
            BOOL rolledBack = presenterRolledBack &&
                [self.router synchronizeRecordForWorker:self
                    presentation:
                        MFSmallWindowSessionPresentationLightweight] &&
                [self.router validateFloatingContractForWorker:self
                    expectedPresentation:
                        MFSmallWindowSessionPresentationLightweight
                         requireSettled:YES
                             diagnostics:NULL
                                    error:&rollbackError];
            [self recordReportEvent:@"minimize-registry-sync-rolled-back"
                            details:@{
                @"rolledBack": @(rolledBack),
                @"presenterRolledBack": @(presenterRolledBack),
                @"rollbackError": rollbackError.localizedDescription ?: @"",
                @"targetError": targetContractError.localizedDescription ?: @"",
                @"targetContract": targetContract ?: @{}
            }
                           terminal:NO];
            if (!rolledBack) {
                [self.router requestCloseWorker:self
                                         reason:
                    @"registry-presentation-sync-failed"];
            }
        }
    }
}

- (void)restoreMinimizedActiveWindow {
    if (self.context.coordinator.state != MFSmallWindowStateEdgeHidden) {
        return;
    }
    NSDictionary<NSString *, id> *sourceContract = nil;
    NSError *sourceContractError = nil;
    if (![self.router validateFloatingContractForWorker:self
            expectedPresentation:MFSmallWindowSessionPresentationEdgeHidden
                 requireSettled:YES
                     diagnostics:&sourceContract
                            error:&sourceContractError]) {
        [self recordReportEvent:@"edge-restore-source-contract-rejected"
                        details:@{
            @"error": sourceContractError.localizedDescription ?: @"",
            @"contract": sourceContract ?: @{}
        }
                       terminal:NO];
        [self.router requestCloseWorker:self
                                 reason:@"edge-restore-source-contract-invalid"];
        return;
    }
    NSError *error = nil;
    if (![self.context.coordinator restoreMinimizedWithError:&error]) {
        NSLog(@"[MeiFlow] small-window action=restore-minimized-failed error=%@",
              error);
        [self recordReportEvent:@"restore-minimized-failed"
                        details:@{@"error": error.localizedDescription ?: @""}
                       terminal:NO];
    } else {
        NSDictionary<NSString *, id> *targetContract = nil;
        NSError *targetContractError = nil;
        BOOL targetStable = [self.router synchronizeRecordForWorker:self
                presentation:MFSmallWindowSessionPresentationMini] &&
            [self.router validateFloatingContractForWorker:self
                expectedPresentation:MFSmallWindowSessionPresentationMini
                     requireSettled:YES
                         diagnostics:&targetContract
                                error:&targetContractError];
        if (targetStable) {
            [self recordReportEvent:@"restored-to-minimized"
                            details:nil
                           terminal:NO];
        } else {
            NSError *rollbackError = nil;
            BOOL presenterRolledBack = [self.context.coordinator
                hideAtEdgeWithError:&rollbackError];
            BOOL rolledBack = presenterRolledBack &&
                [self.router synchronizeRecordForWorker:self
                    presentation:
                        MFSmallWindowSessionPresentationEdgeHidden] &&
                [self.router validateFloatingContractForWorker:self
                    expectedPresentation:
                        MFSmallWindowSessionPresentationEdgeHidden
                         requireSettled:YES
                             diagnostics:NULL
                                    error:&rollbackError];
            [self recordReportEvent:
                @"edge-restore-registry-sync-rolled-back"
                            details:@{
                @"rolledBack": @(rolledBack),
                @"presenterRolledBack": @(presenterRolledBack),
                @"rollbackError": rollbackError.localizedDescription ?: @"",
                @"targetError": targetContractError.localizedDescription ?: @"",
                @"targetContract": targetContract ?: @{}
            }
                           terminal:NO];
            if (!rolledBack) {
                [self.router requestCloseWorker:self
                                         reason:
                    @"registry-presentation-sync-failed"];
            }
        }
    }
}

- (void)hideActiveWindowAtEdge {
    if (self.context.coordinator.state != MFSmallWindowStateMini) {
        return;
    }
    NSDictionary<NSString *, id> *sourceContract = nil;
    NSError *sourceContractError = nil;
    if (![self.router validateFloatingContractForWorker:self
            expectedPresentation:MFSmallWindowSessionPresentationMini
                 requireSettled:YES
                     diagnostics:&sourceContract
                            error:&sourceContractError]) {
        [self recordReportEvent:@"edge-hide-source-contract-rejected"
                        details:@{
            @"error": sourceContractError.localizedDescription ?: @"",
            @"contract": sourceContract ?: @{}
        }
                       terminal:NO];
        [self.router requestCloseWorker:self
                                 reason:@"edge-hide-source-contract-invalid"];
        return;
    }
    NSError *error = nil;
    if (![self.context.coordinator hideAtEdgeWithError:&error]) {
        NSLog(@"[MeiFlow] small-window action=edge-hide-failed error=%@", error);
        [self recordReportEvent:@"edge-hide-failed"
                        details:@{@"error": error.localizedDescription ?: @""}
                       terminal:NO];
    } else {
        NSDictionary<NSString *, id> *targetContract = nil;
        NSError *targetContractError = nil;
        BOOL targetStable = [self.router synchronizeRecordForWorker:self
                presentation:MFSmallWindowSessionPresentationEdgeHidden] &&
            [self.router validateFloatingContractForWorker:self
                expectedPresentation:
                    MFSmallWindowSessionPresentationEdgeHidden
                     requireSettled:YES
                         diagnostics:&targetContract
                                error:&targetContractError];
        if (targetStable) {
            [self recordReportEvent:@"edge-hidden" details:nil terminal:NO];
        } else {
            NSError *rollbackError = nil;
            BOOL presenterRolledBack = [self.context.coordinator
                restoreMinimizedWithError:&rollbackError];
            BOOL rolledBack = presenterRolledBack &&
                [self.router synchronizeRecordForWorker:self
                    presentation:MFSmallWindowSessionPresentationMini] &&
                [self.router validateFloatingContractForWorker:self
                    expectedPresentation:MFSmallWindowSessionPresentationMini
                         requireSettled:YES
                             diagnostics:NULL
                                    error:&rollbackError];
            [self recordReportEvent:@"edge-hide-registry-sync-rolled-back"
                            details:@{
                @"rolledBack": @(rolledBack),
                @"presenterRolledBack": @(presenterRolledBack),
                @"rollbackError": rollbackError.localizedDescription ?: @"",
                @"targetError": targetContractError.localizedDescription ?: @"",
                @"targetContract": targetContract ?: @{}
            }
                           terminal:NO];
            if (!rolledBack) {
                [self.router requestCloseWorker:self
                                         reason:
                    @"registry-presentation-sync-failed"];
            }
        }
    }
}
