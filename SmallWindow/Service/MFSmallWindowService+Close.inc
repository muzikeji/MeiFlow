- (void)closeActiveWindow {
    [self closeActiveWindowWithReason:@"external-request"];
}

// The root close (audit D1, second step): explicit close / disable owns the
// dormant intent and enqueues the focused (or every) record; a bundle session
// overrides this with the worker close in MFSmallWindowBundleSession+Close.inc.
- (void)closeActiveWindowWithReason:(NSString *)reason {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self closeActiveWindowWithReason:reason];
        });
        return;
    }
    // Explicit close/disable also owns dormant intent, even when no record
    // exists yet. Mandatory teardown remains in the separate close queue.
    self.admissionController.pendingRoleRequest = nil;
    [self supersedePendingOpenContinuationsWithReason:
        reason ?: @"external-request"];
    NSArray<MFSmallWindowSessionRecord *> *records =
        self.routingComponent.sessionRegistry.records;
    if (records.count == 0) {
        return;
    }
    BOOL closesAll =
        [reason isEqualToString:@"preference-disabled"];
    if (!closesAll) {
        MFSmallWindowSessionRecord *focused =
            self.routingComponent.sessionRegistry.focusedRecord ?: records.lastObject;
        records = focused == nil ? @[] : @[focused];
    }
    for (MFSmallWindowSessionRecord *record in records) {
        [self enqueueCloseForRecord:record reason:reason];
    }
    if (!self.admissionController.transitionInFlight) {
        [self beginNextPendingRouterClose];
    }
}
