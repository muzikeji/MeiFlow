// A fullscreen -> Mini hand-over keeps the App alive through a single-layer
// presenter (`_UISceneLayerTargetWithContext`): seamless, but UIKit never adds
// a keyboard layer host to such a presenter, so no keyboard could show in that
// window afterwards (device, 395/396; a window opened from the Dock through the
// standard presenter shows it). Once the window has landed, the worker swaps to
// the whole-Scene presenter the direct-existing route uses, through the
// presenter-replacement close (442/443: the Scene stays foreground).
// 446 (B26 experiment): the swap no longer hides behind a frozen snapshot. A
// replicant of the hosted Scene plus a host inserted hidden left a running
// camera preview stale at the first role animation after the swap (device,
// 2026-10-20: WeChat scan froze on Mini -> lightweight, a second Mini ->
// lightweight repaired it; a window opened on the direct-existing route never
// froze). The old host stays mounted until the shell inserts the new one in
// the same transaction, so the swap itself shows no gap.
- (void)normalizeHandoffPresenterAfterLandingWithReason:(NSString *)reason {
    NSAssert(NSThread.isMainThread, @"Presenter normalization runs on main.");
    MFSmallWindowSessionContext *context = self.context;
    MFSmallWindowCoordinator *coordinator = context.coordinator;
    id<MFHostedSceneSession> session = coordinator.activeSession;
    MFSmallWindowShellPresenter *presenter = context.presenter;
    BOOL handoverRoute = context.activeOpenRoute == MFSmallWindowOpenRouteExactOwnerHandoff &&
        [session isKindOfClass:MFSceneSurfaceHandoffSession.class];
    BOOL landedState = coordinator.state == MFSmallWindowStateMini ||
        coordinator.state == MFSmallWindowStateLightweight;
    if (!handoverRoute || context.handoffPresenterNormalizationAttempted ||
        coordinator == nil || session == nil || presenter == nil || !landedState) {
        NSLog(@"[MeiFlow] small-window handoff-normalization stage=skipped bundle=%@ reason=%@ route=%s sessionClass=%@ state=%ld attempted=%d",
              context.bundleIdentifier ?: @"", reason ?: @"",
              MFSmallWindowOpenRouteName(context.activeOpenRoute),
              session == nil ? @"" : NSStringFromClass([session class]),
              (long)coordinator.state, context.handoffPresenterNormalizationAttempted);
        return;
    }
    context.handoffPresenterNormalizationAttempted = YES;
    id scene = [session respondsToSelector:@selector(sceneObject)] ? session.sceneObject : nil;
    id handle = [session respondsToSelector:@selector(sceneHandleObject)] ? session.sceneHandleObject : nil;
    id process = [session respondsToSelector:@selector(clientProcessObject)] ?
        [(MFSceneSurfaceHandoffSession *)session clientProcessObject] : nil;
    NSString *bundleIdentifier = context.bundleIdentifier ?: @"";
    if (scene == nil || handle == nil || process == nil) {
        NSLog(@"[MeiFlow] small-window handoff-normalization stage=skipped bundle=%@ reason=identity-incomplete",
              bundleIdentifier);
        return;
    }
    NSLog(@"[MeiFlow] small-window handoff-normalization stage=started bundle=%@ reason=%@ state=%ld frozen=0 swap=live-v446",
          bundleIdentifier, reason ?: @"", (long)coordinator.state);
    // 443 (B26): the Scene stays foreground through the swap (442), so the
    // provider runs in presenter-replacement mode instead of resuming a
    // backgrounded Scene.
    MFExistingSceneSessionProvider *provider = [[MFExistingSceneSessionProvider alloc]
        initForPresenterReplacementWithExpectedScene:scene handle:handle clientProcess:process];
    id<MFHostedSceneSession> previousSession = session;
    NSDate *startedAt = [NSDate date];
    __weak typeof(self) weakSelf = self;
    [coordinator replaceActiveSessionUsingProvider:provider completion:^(NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self.context.coordinator != coordinator) {
            return;
        }
        BOOL resumed = YES;
        NSTimeInterval elapsed = -[startedAt timeIntervalSinceNow];
        if (error == nil) {
            self.context.activeOpenUsesSceneSurfaceHandoff = NO;
            self.context.activeOpenRoute = MFSmallWindowOpenRouteDirectExistingScene;
            self.context.activeOpenUsesExactExistingScene = YES;
            [[MFSceneTaskLifecycleBridge sharedBridge] stopProtectingSession:previousSession];
            [[MFSceneTaskLifecycleBridge sharedBridge] beginProtectingSession:coordinator.activeSession];
            [self reconcileKeyboardExternalizationStateForReason:@"handoff-presenter-normalized"];
            NSLog(@"[MeiFlow] small-window handoff-normalization stage=completed bundle=%@ elapsedMs=%.0f resumed=%d sessionClass=%@ hostClass=%@",
                  bundleIdentifier, elapsed * 1000.0, resumed,
                  NSStringFromClass([coordinator.activeSession class]),
                  NSStringFromClass([coordinator.hostView class]));
            return;
        }
        NSLog(@"[MeiFlow] small-window handoff-normalization stage=failed bundle=%@ elapsedMs=%.0f resumed=%d error=%@ underlying=%@",
              bundleIdentifier, elapsed * 1000.0, resumed, error.localizedDescription ?: @"",
              [error.userInfo[NSUnderlyingErrorKey] localizedDescription] ?: @"");
        // The keep-alive close already released the hand-over presenter; the
        // window has no content left to show.
        [self closeActiveWindowWithReason:@"handoff-presenter-normalization-failed"];
    }];
}
