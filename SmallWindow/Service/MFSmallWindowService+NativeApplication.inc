- (void)prepareOwnedFullscreenTransitionRequest:(id)request metadata:(NSDictionary *)metadata {
    if (!NSThread.isMainThread || ![metadata[@"source"] isEqual:@"com.apple.springboard"]) return;
    NSString *bundle=[metadata[@"target"] isKindOfClass:NSString.class] ? metadata[@"target"] : nil;
    MFSmallWindowService *root=self.routerMode?self:self.router;
    if (!bundle.length || !root.routingComponent.started || MFResolveSystemLockState(NULL)!=MFSystemLockStateResolutionUnlocked) return;
    MFSmallWindowService *worker=[root.routingComponent serviceFacadeForBundleIdentifier:bundle];
    MFSmallWindowSessionContext *context=worker.context;
    MFWorkspaceHandoffTransaction *handoff=context.activeWorkspaceHandoff;
    if (handoff==nil || handoff.generation!=context.workspaceHandoffGeneration ||
        context.sceneDestructionInvalidated || context.coordinator.activeSession==nil ||
        !context.presenter.liveFullscreenPresentation || !context.presenter.fullscreenVisualReady) return;
    NSDictionary *decision=[handoff prepareNativeFullscreenRequest:request metadata:metadata];
    [worker recordReportEvent:@"fullscreen-native-animation-policy-v352"
        details:@{@"handoff":[handoff diagnosticSnapshot],@"nativeAnimationPolicy":decision} terminal:NO];
}

- (BOOL)acceptsNativeApplicationSource:(NSString *)source target:(NSString *)target {
    MFSmallWindowService *root=self.routerMode?self:self.router;
    return NSThread.isMainThread&&root.routingComponent.started&&source.length&&target.length&&
        MFSmallWindowPreferenceBool(@"SmallWindowEnabled",YES)&&
        MFResolveSystemLockState(NULL)==MFSystemLockStateResolutionUnlocked&&
        MFSmallWindowInstalledApplicationForBundleIdentifier(target)!=nil;
}

- (BOOL)openExternalApplicationBundleIdentifier:(NSString *)bundle outcomeHandler:(void (^)(NSDictionary *))handler {
    return [self admitApplicationBundleIdentifier:bundle conversationIdentifier:nil
        goal:MFSmallWindowRequestGoalAppWindow source:MFSmallWindowRequestSourceExternalApplication
        outcomeHandler:handler];
}

- (void)cancelExternalApplicationRequestIdentifier:(NSString *)identifier {
    MFSmallWindowService *root=self.routerMode?self:self.router;
    if(![root.admissionController.activeNotificationOutcome.snapshot[@"source"]isEqual:@"external-application"]||
       ![root.admissionController.activeNotificationOutcome.requestIdentifier isEqual:identifier])return;
    MFSmallWindowService *worker=[root.routingComponent serviceFacadeForBundleIdentifier:root.admissionController.activeNotificationOutcome.bundleIdentifier];
    MFSmallWindowSessionContext *context=worker.context;
    BOOL ownsOpening=[context.notificationRequestIdentifier isEqual:identifier];
    [root finishNotificationRequestWithIdentifier:identifier reason:@"native-request-cancelled" superseded:YES];
    if(ownsOpening&&[root.routingComponent serviceFacadeForBundleIdentifier:context.bundleIdentifier]==worker&&worker.context==context)
        [root requestCloseWorker:worker reason:@"native-open-cancelled"];
}

- (NSArray<NSDictionary *> *)nativeRoutingSourceCandidates {
    if(!NSThread.isMainThread)return @[];
    MFSmallWindowService *root=self.routerMode?self:self.router;
    NSMutableArray *states=[NSMutableArray new];
    NSString *light=root.routingComponent.sessionRegistry.interactiveRecord.bundleIdentifier;
    NSDictionary *lightState=[root nativeRoutingStateForBundleIdentifier:light];
    if(lightState)[states addObject:lightState];
    NSString *frontmost=nil;
    if(MFResolveFrontmostApplication(&frontmost,NULL)==MFFrontmostApplicationResolutionStateApplication&&
       ![frontmost isEqual:light]) {
        NSDictionary *full=[root nativeRoutingStateForBundleIdentifier:frontmost];
        if([full[@"role"]isEqual:@"fullscreen"])[states addObject:full];
    }
    return states;
}

- (NSDictionary *)nativeRoutingStateForBundleIdentifier:(NSString *)bundle {
    if(!NSThread.isMainThread||!bundle.length)return nil;
    MFSmallWindowService *root=self.routerMode?self:self.router;
    MFSmallWindowService *worker=[root.routingComponent serviceFacadeForBundleIdentifier:bundle];
    MFSmallWindowSessionRecord *record=[root.routingComponent.sessionRegistry recordForBundleIdentifier:bundle];
    MFSmallWindowSessionContext *context=worker.context;
    id scene=nil,handle=nil,process=nil;
    NSString *role=nil,*contextIdentifier=@"";
    if(record&&context&&record.sessionContext==context&&!record.workspaceFullRetained) {
        if(record.isTransitionInFlight||context.isTransitionInFlight||context.sceneDestructionInvalidated||
           context.presenter.liveDismissalStarted||!context.activeHostRevealed)return nil;
        id<MFHostedSceneSession> session=context.coordinator.activeSession;
        scene=session.sceneObject;handle=session.sceneHandleObject;
        process=MFContentLayoutObject(scene,@"clientProcess");
        role=record.presentation==MFSmallWindowSessionPresentationLightweight?@"lightweight":
            record.presentation==MFSmallWindowSessionPresentationMini?@"mini":
            record.presentation==MFSmallWindowSessionPresentationEdgeHidden?@"edge":nil;
        contextIdentifier=context.contextIdentifier;
    } else {
        NSString *frontmost=nil;
        if(MFResolveFrontmostApplication(&frontmost,NULL)!=MFFrontmostApplicationResolutionStateApplication||
           ![frontmost isEqual:bundle]||!MFResolveUniqueApplicationSceneIdentity(bundle,&scene,&handle,&process,NULL))return nil;
        role=@"fullscreen";
    }
    if(!role||!scene||!handle||!process)return nil;
    BOOL userActionVisible=([role isEqual:@"lightweight"]||[role isEqual:@"mini"])&&
        context.presenter.hostRevealed&&context.presenter.inputContractSatisfied&&
        !context.presenter.systemSwitcherVisuallyOccluded&&!root.routingComponent.switcherVisualOcclusionActive&&
        MFResolveSystemLockState(NULL)==MFSystemLockStateResolutionUnlocked&&
        !MFSystemOverlayOccludesStablePresentations(NULL);
    return @{@"bundle":bundle,@"role":role,@"context":contextIdentifier ?: @"",
        @"userActionVisible":@(userActionVisible),
        @"requestIdentifier":context.notificationRequestIdentifier ?: @"",
        @"operation":@(record.operationGeneration),
        @"pid":@(MFContentLayoutScenePID(scene)),
        @"scene":scene,@"handle":handle,@"sceneToken":MFSmallWindowObjectToken(scene),
        @"handleToken":MFSmallWindowObjectToken(handle),@"processToken":MFSmallWindowObjectToken(process)};
}

- (void)closeNativeRoutingState:(NSDictionary *)state {
    NSDictionary *current=[self nativeRoutingStateForBundleIdentifier:state[@"bundle"]];
    if(!current||[current[@"role"]isEqual:@"fullscreen"])return;
    if (![current[@"context"] isEqual:state[@"context"]]) return;
    if (state[@"operation"] == nil || current[@"operation"] == nil) return;
    MFSmallWindowIdentityValue *expected =
        [[MFSmallWindowIdentityValue alloc]
            initWithBundleIdentifier:state[@"bundle"]
                           sceneToken:state[@"sceneToken"]
                          handleToken:state[@"handleToken"]
                         processToken:state[@"processToken"]
                           generation:[state[@"operation"] unsignedIntegerValue]
                                owner:MFSmallWindowValidationOwnerFloating
                                phase:MFSmallWindowValidationPhaseNativeClose];
    MFSmallWindowIdentityValue *observed =
        [[MFSmallWindowIdentityValue alloc]
            initWithBundleIdentifier:current[@"bundle"]
                           sceneToken:current[@"sceneToken"]
                          handleToken:current[@"handleToken"]
                         processToken:current[@"processToken"]
                           generation:[current[@"operation"] unsignedIntegerValue]
                                owner:MFSmallWindowValidationOwnerFloating
                                phase:MFSmallWindowValidationPhaseNativeClose];
    MFSmallWindowValidationResult *identityResult =
        MFSmallWindowValidateIdentity(expected, observed);
    if(!identityResult.valid)return;
    if(state[@"pid"]&&![current[@"pid"]isEqual:state[@"pid"]])return;
    MFSmallWindowService *root=self.routerMode?self:self.router;
    [root requestCloseWorker:[root.routingComponent serviceFacadeForBundleIdentifier:state[@"bundle"]] reason:@"native-return-to-source"];
}
