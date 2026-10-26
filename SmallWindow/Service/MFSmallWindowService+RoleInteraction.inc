// Environmental admission is separate from exact Scene/lease integrity.
// System UI can make a valid window temporarily non-interactive.
- (BOOL)hasPendingSceneDestructionCleanup {
    for (MFSmallWindowService *worker in self.routingComponent.serviceFacadeWorkersSnapshot) {
        if (!worker.context.sceneDestructionInvalidated ||
            !worker.context.transitionInFlight) continue;
        MFSmallWindowSessionRecord *record = [self.routingComponent.sessionRegistry
            recordForBundleIdentifier:worker.context.bundleIdentifier];
        if (record.sessionContext == worker.context && record.transitionInFlight) return YES;
    }
    return NO;
}

- (NSString *)floatingIntentDeferralReason {
    if (self.admissionController.transitionInFlight) return @"router-transition";
    if ([self hasPendingSceneDestructionCleanup]) return @"scene-destruction-cleanup";
    return [self floatingEnvironmentDeferralReason];
}

- (NSString *)floatingEnvironmentDeferralReason {
    if (self.routingComponent.lockStateRecoveryInFlight || self.routingComponent.lockStateRecoveryWitnessArmed)
        return @"lock-recovery";
    if (self.routingComponent.switcherVisualOcclusionActive) return @"app-switcher";
    if (MFResolveSystemLockState(NULL) != MFSystemLockStateResolutionUnlocked)
        return @"system-locked-or-unresolved";
    if (MFSystemOverlayOccludesStablePresentations(NULL)) return @"system-overlay";
    return @"";
}

- (void)schedulePendingFloatingIntentDrain {
    if (!self.routerMode || (self.admissionController.pendingRoleRequest == nil && self.admissionController.pendingOpenRequests.count == 0) ||
        self.admissionController.pendingFloatingIntentDrainScheduled) return;
    self.admissionController.pendingFloatingIntentDrainScheduled = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil) return;
        self.admissionController.pendingFloatingIntentDrainScheduled = NO;
        // Read the latest request at execution time, after UIKit's observer
        // stack has unwound. Required close cleanup keeps its queue priority.
        if (self.admissionController.pendingRoleRequest != nil || self.admissionController.pendingOpenRequests.count > 0)
            [self drainPendingRouterRequest];
    });
}

// Global intents. A presentation gesture never picks a victim by itself.
- (void)executeRoleChangeForWorker:(MFSmallWindowService *)worker
                           action:(MFSmallWindowRoleAction)action
                           replay:(BOOL)replay {
    NSAssert(NSThread.isMainThread, @"Role requests are main-thread-owned");
    if (!self.routerMode || worker == nil ||
        [self.routingComponent serviceFacadeForBundleIdentifier:worker.context.bundleIdentifier] != worker) {
        return;
    }
    MFSmallWindowSessionRecord *record = [self.routingComponent.sessionRegistry
        recordForBundleIdentifier:worker.context.bundleIdentifier];
    if (record == nil || record.sessionContext != worker.context ||
        !MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES)) return;
    if (!replay) {
        if (action != MFSmallWindowRoleActionMinimize) {
            [worker.context.presenter clearPendingMiniAnchorOverride];
        }
        [self supersedePendingOpenContinuationsWithReason:@"user-floating-role-change"];
    }
    NSDictionary *request = @{
        @"bundleIdentifier": record.bundleIdentifier,
        @"recordIdentifier": record.recordIdentifier,
        @"contextIdentifier": worker.context.contextIdentifier,
        @"action": @(action)
    };
    if ([self floatingIntentDeferralReason].length > 0) {
        NSMutableDictionary *queued = [request mutableCopy];
        if (self.admissionController.pendingRoleRequest[@"retiringContextIdentifier"] != nil) {
            queued[@"retiringContextIdentifier"] =
                self.admissionController.pendingRoleRequest[@"retiringContextIdentifier"];
        }
        self.admissionController.pendingRoleRequest = queued;
        // Cancellation may finish old cleanup and drain synchronously. The
        // replacement role must already own its queue position.
        for (MFSmallWindowService *owner in self.routingComponent.serviceFacadeWorkersSnapshot) {
            [owner.context cancelPendingWorkspaceRestorationWithReason:
                @"superseded-by-role-intent"];
        }
        return;
    }
    self.admissionController.pendingRoleRequest = nil;
    MFSmallWindowRoleChangePlan *plan = [self.routingComponent.sessionRegistry roleChangePlanForRecord:record action:action];
    if (plan.kind == MFSmallWindowRoleChangeRejected) return;
    if (plan.kind == MFSmallWindowRoleChangeRetireThenMove) {
        MFSmallWindowService *victim = [self.routingComponent serviceFacadeForBundleIdentifier:plan.otherRecord.bundleIdentifier];
        if (victim == nil || victim.context != plan.otherRecord.sessionContext) return;
        NSMutableDictionary *pending = [request mutableCopy];
        pending[@"retiringContextIdentifier"] = victim.context.contextIdentifier;
        self.admissionController.pendingRoleRequest = pending;
        // Existing close-preserving-task path removes only the old floating role.
        // It never activates a historical underlay or parks another App at Edge.
        [self requestCloseWorker:victim reason:@"role-slot-replaced-to-background"];
        return;
    }
    if (plan.kind == MFSmallWindowRoleChangeEnterFullscreen) {
        // Fullscreen keeps its native async owner/lease transaction, including
        // its own admission and completion. Do not unlock it synchronously.
        [worker enterFullscreen];
        return;
    }
    self.admissionController.transitionInFlight = YES;
    self.admissionController.transitionBundleIdentifier = record.bundleIdentifier;
    self.admissionController.transitionGeneration += 1;
    NSUInteger roleGeneration = self.admissionController.transitionGeneration;
    BOOL succeeded = NO;
    self.admissionController.transitionRequiresGeneration = NO;
    [self.routingComponent.launcherController setInputSuppressedForTransition:YES];
    [self reconcileKeyboardExternalizationStateForReason:@"role-intent-started"];
    if (plan.kind == MFSmallWindowRoleChangeExchange) {
        NSError *error = nil;
        succeeded = [self exchangeInteractiveRecord:record withMountedRecord:plan.otherRecord
            preserveInteractivePendingAnchor:YES error:&error];
    } else {
        switch (action) {
            case MFSmallWindowRoleActionMinimize:
            case MFSmallWindowRoleActionYieldToWorkspace:
                [worker performMinimizeActiveWindow];
                break;
            case MFSmallWindowRoleActionHideAtEdge:
                [worker performHideActiveWindowAtEdge];
                break;
            case MFSmallWindowRoleActionRestoreMini:
                [worker performRestoreMinimizedActiveWindow];
                break;
            case MFSmallWindowRoleActionFullscreen:
                // Handled by the native-transaction plan above.
                break;
        }
    }
    if (plan.kind != MFSmallWindowRoleChangeExchange) {
        succeeded = [self.routingComponent.sessionRegistry recordForBundleIdentifier:record.bundleIdentifier] == record &&
            record.presentation == plan.targetPresentation && !record.isTransitionInFlight;
    }
    // Native owner operations inside failure cleanup may have queued work;
    // only release this exact synchronous role transaction.
    if (self.admissionController.transitionInFlight && self.admissionController.transitionGeneration == roleGeneration &&
        [self.admissionController.transitionBundleIdentifier isEqualToString:record.bundleIdentifier]) {
        [self finishRouterTransitionForBundleIdentifier:record.bundleIdentifier reason:succeeded ? @"role-intent-completed" : @"role-intent-failed"];
    }
}

- (void)requestRoleChangeForWorker:(MFSmallWindowService *)worker action:(MFSmallWindowRoleAction)action {
    [self executeRoleChangeForWorker:worker action:action replay:NO];
}

- (BOOL)drainPendingRoleRequest {
    if (self.admissionController.pendingRoleRequest == nil) return NO;
    // A deferred user intent still owns this queue position. Later public
    // intents explicitly supersede it; internal replay cannot jump ahead.
    if ([self floatingIntentDeferralReason].length > 0) return YES;
    NSDictionary *request = self.admissionController.pendingRoleRequest;
    self.admissionController.pendingRoleRequest = nil;
    MFSmallWindowService *worker = [self.routingComponent serviceFacadeForBundleIdentifier:request[@"bundleIdentifier"]];
    MFSmallWindowSessionRecord *record = [self.routingComponent.sessionRegistry recordForBundleIdentifier:request[@"bundleIdentifier"]];
    if (worker == nil || record == nil || record.sessionContext != worker.context ||
        ![record.recordIdentifier isEqualToString:request[@"recordIdentifier"]] ||
        ![worker.context.contextIdentifier isEqualToString:request[@"contextIdentifier"]]) return NO;
    [self executeRoleChangeForWorker:worker action:[request[@"action"] unsignedIntegerValue] replay:YES];
    return self.admissionController.transitionInFlight;
}

- (NSArray<NSValue *> *)globalInputExclusionRectsForPresenter:(MFSmallWindowShellPresenter *)presenter {
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    NSMutableArray<NSValue *> *rects =
        [[root.routingComponent.launcherController globalManagementInputRects] mutableCopy] ?:
            [NSMutableArray array];
    BOOL lightweight = presenter.presentationMode ==
        MFSmallWindowShellPresentationModeLightweight;
    for (MFSmallWindowService *worker in root.routingComponent.serviceFacadeWorkersSnapshot) {
        MFSmallWindowShellPresenter *other = worker.context.presenter;
        if (other == nil || other == presenter) continue;
        if ([other hasPresentedInteraction] || other.presentationMode == MFSmallWindowShellPresentationModeEdgeHidden ||
            (lightweight && other.presentationMode == MFSmallWindowShellPresentationModeMini)) {
            [rects addObjectsFromArray:[other globalManagementInputRects]];
        }
    }
    return rects;
}
