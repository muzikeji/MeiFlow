// Read-only inspection requested by a bounded App pulse, never a role command.
- (NSArray *)diagnosticRemoteLayersForView:(UIView *)view {
    if(!view)return @[];
    NSMutableArray<CALayer *> *queue=[NSMutableArray arrayWithObject:view.layer];
    NSMutableArray *result=[NSMutableArray new];NSUInteger visited=0;
    while(queue.count&&visited++<256&&result.count<8) {
        CALayer *layer=queue.lastObject;[queue removeLastObject];
        SEL selector=NSSelectorFromString(@"contextId");
        Method m=class_getInstanceMethod(layer.class,selector);
        if(m&&method_getNumberOfArguments(m)==2) {
            NSMethodSignature *sig=[NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(m)];
            if(sig.methodReturnType[0]=='I'&&sig.methodReturnLength==sizeof(uint32_t)) {
                uint32_t context=0;NSInvocation *call=[NSInvocation invocationWithMethodSignature:sig];
                call.target=layer;call.selector=selector;
                @try {[call invoke];[call getReturnValue:&context];} @catch(__unused NSException *e) {}
                [result addObject:@{@"class":NSStringFromClass(layer.class),@"context":@(context),
                    @"hidden":@(layer.hidden),@"opacity":@(layer.opacity),@"bounds":NSStringFromCGRect(layer.bounds)}];
            }
        }
        for(CALayer *child in layer.sublayers)if(queue.count<256)[queue addObject:child];
    }
    return result;
}

- (void)handleAppDiagnosticPulse:(NSNotification *)notification {
    // Apps send pulses only with verbose diagnostics (431); an App started
    // before they were switched off still finds nothing logged here.
    if(!MFVerboseLoggingEnabled())return;
    if(!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(),^{[self handleAppDiagnosticPulse:notification];});return;
    }
    NSDictionary *pulse=notification.userInfo;NSString *bundle=pulse[@"bundleIdentifier"];
    MFSmallWindowService *worker=[self.routingComponent serviceFacadeForBundleIdentifier:bundle];MFSmallWindowSessionContext *context=worker.context;
    id<MFHostedSceneSession> session=context.coordinator.activeSession ?: context.workspaceFullRetainedSession;
    id scene=[session respondsToSelector:@selector(sceneObject)]?session.sceneObject:context.expectedDemotionScene;
    NSString *sceneID=MFContentLayoutObject(scene,@"identifier");
    NSInteger pid=MFContentLayoutScenePID(scene);
    BOOL matches=scene!=nil && pid==[pulse[@"sourcePID"]integerValue] &&
        ([pulse[@"sceneIdentifier"]length]==0||[pulse[@"sceneIdentifier"]isEqual:sceneID]);
    NSString *front=nil;MFFrontmostApplicationResolutionState frontState=MFResolveFrontmostApplication(&front,NULL);
    NSDictionary *summary=@{@"bundle":bundle ?: @"",@"reason":pulse[@"reason"] ?: @"",@"sequence":pulse[@"sequence"] ?: @0,
        @"clientPID":pulse[@"sourcePID"] ?: @0,@"worker":@(worker!=nil),@"exactSceneProcess":@(matches),
        @"frontmost":front ?: @"",@"frontmostState":@(frontState),@"displayOrientation":@(MFResolveMainDisplayOrientation(NULL)),
        @"role":context.coordinator?MFSmallWindowStateName(context.coordinator.state):@"no-coordinator",
        @"transition":@(context.isTransitionInFlight)};
    NSData *data=[NSJSONSerialization dataWithJSONObject:summary options:NSJSONWritingSortedKeys error:nil];
    MFVerboseLog(@"[MeiFlow] app-lifecycle-server data=%@",[[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding]);
    if(!matches||![pulse[@"reason"] hasPrefix:@"capture-"])return;
    NSDictionary *life=MFApplicationSceneLifecycleSnapshot(scene);
    id presenter=[session respondsToSelector:@selector(scenePresenterObject)]?session.scenePresenterObject:nil;
    id target=MFContentLayoutObject(presenter,@"layerTarget");
    UIView *native=[[MFSceneOwnerHandoffController sharedController] nativeSourceViewForExactScene:scene];
    NSDictionary *surface=@{@"bundle":bundle,@"sequence":pulse[@"sequence"],@"scene":sceneID ?: @"",@"nativePID":@(pid),
        @"foreground":life[@"foreground"] ?: @NO,@"backgrounded":life[@"backgrounded"] ?: @YES,
        @"host":MFSmallWindowObjectToken(session.hostView),@"nativeSource":MFSmallWindowObjectToken(native),
        @"target":MFSmallWindowObjectToken(target),@"hostLayers":[self diagnosticRemoteLayersForView:session.hostView],
        @"sourceLayers":[self diagnosticRemoteLayersForView:native],@"owner":@(context.surfaceLease.owner),
        @"phase":@(context.surfaceLease.transferPhase)};
    data=[NSJSONSerialization dataWithJSONObject:surface options:NSJSONWritingSortedKeys error:nil];
    MFVerboseLog(@"[MeiFlow] app-lifecycle-surface data=%@",[[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding]);
}


- (void)reconcileCameraAccessScope {
    if(!NSThread.isMainThread) {dispatch_async(dispatch_get_main_queue(),^{[self reconcileCameraAccessScope];});return;}
    MFSmallWindowService *root=self.routerMode?self:self.router;
    if(!root)return;
    BOOL enabled=MFSmallWindowPreferenceBool(@"SmallWindowEnabled",YES) &&
        MFResolveSystemLockState(NULL)==MFSystemLockStateResolutionUnlocked && !root.routingComponent.switcherVisualOcclusionActive;
    NSMutableArray *entries=[NSMutableArray new];
    if(enabled)for(NSString *bundle in [root.routingComponent.serviceFacadeBundleIdentifiersSnapshot sortedArrayUsingSelector:@selector(compare:)]) {
        MFSmallWindowSessionContext *c=((MFSmallWindowService *)[root.routingComponent serviceFacadeForBundleIdentifier:bundle]).context;
        if(c.sceneDestructionInvalidated||c.presenter.liveDismissalStarted)continue;
        MFSmallWindowSessionRecord *record=[root.routingComponent.sessionRegistry recordForBundleIdentifier:bundle];
        MFSmallWindowState state=c.coordinator?c.coordinator.state:MFSmallWindowStateClosed;
        BOOL opening=c.openTransaction.isInFlight && [c.openTransaction.deadline timeIntervalSinceNow]>0;
        // 448 (B26): a record retained by a MeiFlow fullscreen handoff stays out
        // of the scope, except while its own open transaction (the shrink back
        // into a small window) is in flight. The record keeps the retained flag
        // until the floating commit, but mediaserverd asks for background camera
        // access the moment the App leaves the fullscreen layout, before that
        // commit; an empty list there stops the App's camera session for good
        // (device, 2026-10-20: WeChat scan froze after fullscreen -> Mini).
        if(record.workspaceFullRetained&&!opening)continue;
        NSString *role=nil;
        if(opening&&state!=MFSmallWindowStateClosing&&state!=MFSmallWindowStateEdgeHidden)role=@"opening";
        else if(!c.openTransaction.isInFlight&&c.activeHostRevealed)
            role=state==MFSmallWindowStateLightweight?@"lightweight":state==MFSmallWindowStateMini?@"mini":nil;
        if(!role)continue;
        NSMutableDictionary *entry=[@{@"bundle":bundle,@"role":role,@"context":c.contextIdentifier ?: @""}mutableCopy];
        if([role isEqual:@"opening"])entry[@"deadline"]=c.openTransaction.deadline;
        [entries addObject:entry];if(entries.count==3)break;
    }
    [MFCameraAccessState publishEntries:entries enabled:enabled];
}
