- (BOOL)validateCallbackContext:(MFSmallWindowSessionContext *)context
                     generation:(NSUInteger)generation
                     coordinator:(MFSmallWindowCoordinator *)coordinator {
    MFSmallWindowWorker *typedWorker = self.workerComponent;
    if (self == nil || self.routerMode || typedWorker == nil) {
        return NO;
    }
    MFSmallWindowWorkerExecutionIdentityResult *localIdentity =
        [typedWorker validateCurrentIdentityForContext:context
                                           coordinator:coordinator
                                            generation:generation];
    if (!localIdentity.valid) {
        return NO;
    }
    NSString *activeRequestBundleIdentifier =
        coordinator.activeRequest.bundleIdentifier;
    if (activeRequestBundleIdentifier.length > 0 &&
        ![typedWorker.bundleIdentifier
            isEqualToString:activeRequestBundleIdentifier]) {
        return NO;
    }
    MFSmallWindowSessionRecord *record =
        [self.router.routingComponent.sessionRegistry recordForBundleIdentifier:
            context.bundleIdentifier];
    MFSmallWindowWorker *registeredWorker =
        [self.router.routerComponent workerForBundleIdentifier:
            context.bundleIdentifier];
    return record != nil && record.sessionContext == context &&
        record.operationGeneration == generation &&
        registeredWorker == typedWorker;
}

- (void)performMinimizeActiveWindow {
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
            // Route one role transition through the typed Worker execution
            // command boundary; the bound handler still writes the existing
            // façade-owned report store and terminal policy.
            [self.workerComponent recordReportEvent:@"minimized"
                                           details:nil
                                          terminal:NO];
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

- (void)performRestoreMinimizedActiveWindow {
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

- (void)performHideActiveWindowAtEdge {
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

- (void)minimizeActiveWindow {
    [self.router requestRoleChangeForWorker:self action:MFSmallWindowRoleActionMinimize];
}
- (void)restoreMinimizedActiveWindow {
    [self.router requestRoleChangeForWorker:self action:MFSmallWindowRoleActionRestoreMini];
}
- (void)hideActiveWindowAtEdge {
    [self.router requestRoleChangeForWorker:self action:MFSmallWindowRoleActionHideAtEdge];
}
