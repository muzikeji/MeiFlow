- (void)issueBootstrapWorkspaceOpenForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                generation:
        (NSUInteger)generation
                                     reservationIdentifier:
        (NSString *)reservationIdentifier
                                                completion:
        (void (^)(BOOL attempted,
                  BOOL issued,
                  NSTimeInterval duration,
                  NSException *exception))completion {
    NSAssert(NSThread.isMainThread,
             @"Bootstrap Workspace issuance must be armed on main");
    if (bundleIdentifier.length == 0 || generation == 0 ||
        reservationIdentifier.length == 0 || completion == nil ||
        self.context.bootstrapWorkspaceIssuanceGate != nil) {
        completion(NO, NO, 0.0, nil);
        return;
    }
    MFSmallWindowWorkspaceIssuanceGate *gate =
        [[MFSmallWindowWorkspaceIssuanceGate alloc]
            initWithGeneration:generation
            reservationIdentifier:reservationIdentifier];
    self.context.bootstrapWorkspaceIssuanceGate = gate;
    dispatch_async(self.context.workspaceOpenQueue, ^{
        @autoreleasepool {
            BOOL attempted = [gate beginIssuance];
            if (!attempted) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    MFVerboseLog(@"[MeiFlow] small-window evidence stage=bootstrap-workspace-launch-skipped-v185 bundle=%@ generation=%lu reservation=%@ cancelledBeforeIssuance=%d systemWorkspaceInvoked=0 businessMutation=0",
                          bundleIdentifier,
                          (unsigned long)generation,
                          reservationIdentifier,
                          gate.cancelled);
                    completion(NO, NO, 0.0, nil);
                });
                return;
            }
            NSDate *startedAt = [NSDate date];
            BOOL issued = NO;
            NSException *exception = nil;
            @try {
                issued = MFOpenApplicationWithSystemWorkspace(
                    bundleIdentifier);
            } @catch (NSException *caughtException) {
                exception = caughtException;
            }
            NSTimeInterval duration = -startedAt.timeIntervalSinceNow;
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(YES, issued, duration, exception);
            });
        }
    });
}
