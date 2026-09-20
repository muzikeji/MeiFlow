#define MFQQAvatarTemplateCanonicalEvidenceOnly YES

- (void)observeQQAvatarViewNaturalBindForView:(id)view
                                       peerUIN:(id)peerUIN
                                      chatType:(int)chatType {
    if (view == nil || (chatType != 1 && chatType != 2) ||
        peerUIN == nil) {
        return;
    }
    MFQQAvatarViewSpikePeerKind peerKind =
        [peerUIN isKindOfClass:NSString.class] ?
            MFQQAvatarViewSpikePeerKindString :
        [peerUIN isKindOfClass:NSNumber.class] ?
            MFQQAvatarViewSpikePeerKindNumber :
            MFQQAvatarViewSpikePeerKindUnknown;
    if (peerKind == MFQQAvatarViewSpikePeerKindUnknown) {
        return;
    }
    NSString *peerValue = MFQuickReplyStringFromValue(peerUIN);
    if (peerValue.length == 0) {
        return;
    }
    NSString *peerClassName = NSStringFromClass([peerUIN class]) ?: @"";
    [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
        setAssociationValue:@{
            @"peerValue": peerValue,
            @"peerKind": @(peerKind),
            @"peerClass": peerClassName,
            @"chatType": @(chatType),
        }
        forView:view
        kind:MFPlatformQuickReplyHookAssociationKindQQAvatarSpikeNaturalBinding];
    if (self.qqAvatarViewSpikePeerKind ==
            MFQQAvatarViewSpikePeerKindUnknown) {
        self.qqAvatarViewSpikePeerKind = peerKind;
        self.qqAvatarViewSpikePeerClassName = peerClassName;
        NSLog(@"[MeiFlow] qq-avatar-view-spike event=peer-contract source=native-list-bind peerKind=%lu peerClass=%@ chatTypeSupported=1 oneSession=1 observerOnly=1 identityLogged=0 pathLogged=0 avatarBytesLogged=0",
              (unsigned long)peerKind, peerClassName);
    }
}

- (void)observeQQAvatarViewNaturalLoadForView:(id)view
                                      identity:(id)identity
                                          type:(int64_t)type
                                       sceneID:(int64_t)sceneID
                                          size:(int64_t)size
                                         shape:(int64_t)shape
                                     parameter:(id)parameter {
    NSDictionary<NSString *, id> *binding =
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            associationValueForView:view
            kind:MFPlatformQuickReplyHookAssociationKindQQAvatarSpikeNaturalBinding];
    NSNumber *chatTypeValue = [binding[@"chatType"]
        isKindOfClass:NSNumber.class] ? binding[@"chatType"] : nil;
    NSString *boundPeer = [binding[@"peerValue"]
        isKindOfClass:NSString.class] ? binding[@"peerValue"] : nil;
    MFQQAvatarViewSpikePeerKind peerKind =
        [binding[@"peerKind"] unsignedIntegerValue];
    int chatType = chatTypeValue.intValue;
    if (boundPeer.length == 0 || (chatType != 1 && chatType != 2)) {
        return;
    }
    MFQQAvatarViewSpikePeerKind identityKind =
        [identity isKindOfClass:NSString.class] ?
            MFQQAvatarViewSpikePeerKindString :
        [identity isKindOfClass:NSNumber.class] ?
            MFQQAvatarViewSpikePeerKindNumber :
            MFQQAvatarViewSpikePeerKindUnknown;
    NSString *identityValue = MFQuickReplyStringFromValue(identity);
    BOOL identityMatchesBoundPeer = identityValue.length > 0 &&
        [identityValue isEqualToString:boundPeer];
    NSString *identityClass = identity == nil ? @"" :
        NSStringFromClass([identity class]);
    NSString *parameterClass = parameter == nil ? @"" :
        NSStringFromClass([parameter class]);
    BOOL parameterShapeSane = type >= 0 && type <= 32 &&
        sceneID >= 0 && sceneID <= 10000 && size > 0 && size <= 2048 &&
        shape >= 0 && shape <= 32;
    NSNumber *chatTypeKey = @(chatType);
    MFQQAvatarParameterTemplateTracker *tracker =
        self.qqAvatarParameterTemplateTrackersByChatType[chatTypeKey];
    if (tracker == nil) {
        tracker = [MFQQAvatarParameterTemplateTracker new];
        self.qqAvatarParameterTemplateTrackersByChatType[chatTypeKey] =
            tracker;
    }
    NSDictionary<NSString *, NSNumber *> *parameterMetadata =
        [tracker observeParameter:parameter
                         identity:identityValue ?: @""
                             peer:boundPeer];
    BOOL parameterTemplateReady =
        [parameterMetadata[@"templateReady"] boolValue];
    BOOL contractReady = peerKind == MFQQAvatarViewSpikePeerKindString &&
        identityKind == MFQQAvatarViewSpikePeerKindString &&
        identityMatchesBoundPeer && parameterShapeSane &&
        parameterTemplateReady;
    NSString *signature = [NSString stringWithFormat:
        @"%d|%lu|%lu|%@|%lld|%lld|%lld|%lld|%@|%d|%d|%d|%d",
        chatType, (unsigned long)peerKind, (unsigned long)identityKind,
        identityClass, (long long)type, (long long)sceneID,
        (long long)size, (long long)shape, parameterClass,
        identityMatchesBoundPeer,
        [parameterMetadata[@"comparisonAvailable"] boolValue],
        [parameterMetadata[@"identityDistinctFromFirst"] boolValue],
        parameterTemplateReady];
    BOOL firstSignature =
        ![self.qqAvatarViewNaturalLoadSignatures containsObject:signature] &&
        self.qqAvatarViewNaturalLoadSignatures.count < 32;
    if (firstSignature) {
        [self.qqAvatarViewNaturalLoadSignatures addObject:signature];
        NSLog(@"[MeiFlow] qq-avatar-view-spike event=natural-load-contract chatType=%d peerKind=%lu identityKind=%lu identityPresent=%d identityClass=%@ identityMatchesBoundPeer=%d type=%lld sceneID=%lld size=%lld shape=%lld parameterPresent=%d parameterClass=%@ parameterDictionary=%d parameterCount=%lu safeScalarTree=%d identityCoupled=%d mutableObjectPresent=%d customObjectPresent=%d overLimit=%d comparisonAvailable=%d identityDistinctFromFirst=%d sameObjectAsFirst=%d dictionaryEqual=%d keySetEqual=%d valueShapeEqual=%d copyEqual=%d parameterTemplateReady=%d parameterShapeSane=%d contractReady=%d observerOnly=1 oneSession=1 parameterKeysLogged=0 parameterValuesLogged=0 identityLogged=0 pathLogged=0 avatarBytesLogged=0",
              chatType, (unsigned long)peerKind,
              (unsigned long)identityKind, identity != nil, identityClass,
              identityMatchesBoundPeer, (long long)type,
              (long long)sceneID, (long long)size, (long long)shape,
              parameter != nil, parameterClass,
              [parameterMetadata[@"parameterDictionary"] boolValue],
              (unsigned long)[parameterMetadata[@"parameterCount"]
                  unsignedIntegerValue],
              [parameterMetadata[@"safeScalarTree"] boolValue],
              [parameterMetadata[@"identityCoupled"] boolValue],
              [parameterMetadata[@"mutableObjectPresent"] boolValue],
              [parameterMetadata[@"customObjectPresent"] boolValue],
              [parameterMetadata[@"overLimit"] boolValue],
              [parameterMetadata[@"comparisonAvailable"] boolValue],
              [parameterMetadata[@"identityDistinctFromFirst"] boolValue],
              [parameterMetadata[@"sameObjectAsFirst"] boolValue],
              [parameterMetadata[@"dictionaryEqual"] boolValue],
              [parameterMetadata[@"keySetEqual"] boolValue],
              [parameterMetadata[@"valueShapeEqual"] boolValue],
              [parameterMetadata[@"copyEqual"] boolValue],
              parameterTemplateReady,
              parameterShapeSane, contractReady);
    }
    if (parameterTemplateReady &&
        ![self.qqAvatarCanonicalTemplateLoggedChatTypes
            containsObject:chatTypeKey]) {
        NSString *canonicalJSON = [tracker copyCanonicalJSONIfReady];
        if (canonicalJSON.length > 0) {
            [self.qqAvatarCanonicalTemplateLoggedChatTypes
                addObject:chatTypeKey];
            NSLog(@"[MeiFlow] qq-avatar-view-spike event=parameter-template-canonical chatType=%d canonicalJSON=%@ genericOnly=1 controlledLoadEnabled=0 userAuthorized=1 parameterKeysLogged=1 parameterValuesLogged=1 identityLogged=0 peerLogged=0 pathLogged=0 avatarBytesLogged=0",
                  chatType, canonicalJSON);
        }
    }
    if (!contractReady ||
        self.qqAvatarViewNaturalLoadContractsByChatType[@(chatType)] != nil) {
        return;
    }
    NSDictionary *parameterTemplate = [tracker copyTemplateIfReady];
    if (parameterTemplate == nil) {
        return;
    }
    self.qqAvatarViewNaturalLoadContractsByChatType[chatTypeKey] = @{
        @"peerKind": @(peerKind),
        @"identityKind": @(identityKind),
        @"identityMatchesBoundPeer": @(identityMatchesBoundPeer),
        @"parameterTemplateReady": @YES,
        @"parameterTemplate": parameterTemplate,
        @"safeScalarTree": parameterMetadata[@"safeScalarTree"],
        @"identityDistinctFromFirst":
            parameterMetadata[@"identityDistinctFromFirst"],
        @"dictionaryEqual": parameterMetadata[@"dictionaryEqual"],
        @"keySetEqual": parameterMetadata[@"keySetEqual"],
        @"valueShapeEqual": parameterMetadata[@"valueShapeEqual"],
        @"copyEqual": parameterMetadata[@"copyEqual"],
        @"type": @(type),
        @"sceneID": @(sceneID),
        @"size": @(size),
        @"shape": @(shape),
    };
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf scheduleQQAvatarViewControlledSpikeIfPossible];
    });
}

- (NSDictionary<NSString *, NSNumber *> *)
    qqAvatarViewSpikeSampleStateForSession:
        (MFPlatformQuickReplySession *)session
                                      view:(UIView *)view
                                  baseline:(NSData *)baseline {
    MFQQDisplayCapabilityRegistry *capabilities = self.qqDisplayCapabilities;
    Class serviceClass = NSClassFromString(MFObservedQQProAvatarServiceClass);
    IMP memoryImplementation = [capabilities implementationForCapability:
        MFQQDisplayCapabilityAvatarMemory];
    IMP pathImplementation = [capabilities implementationForCapability:
        MFQQDisplayCapabilityAvatarPathProvider];
    id memoryImage = MFQQDisplayInvokeAvatarValue(
        serviceClass,
        NSSelectorFromString(
            @"loadAvatarImageInMemoryWithIdentity:type:size:shape:"),
        memoryImplementation, session.qqAvatarProviderIdentity,
        session.qqAvatarProviderType, session.qqAvatarProviderSize,
        session.qqAvatarProviderShape);
    NSData *memoryData = [memoryImage isKindOfClass:UIImage.class] ?
        MFQuickReplyNormalizedAvatarData(memoryImage) : nil;
    id providerPath = MFQQDisplayInvokeAvatarValue(
        serviceClass,
        NSSelectorFromString(
            @"getAvatarPathWithIdentity:type:size:shape:"),
        pathImplementation, session.qqAvatarProviderIdentity,
        session.qqAvatarProviderType, session.qqAvatarProviderSize,
        session.qqAvatarProviderShape);
    NSData *pathData = MFQuickReplyAvatarDataFromLocalPath(providerPath);
    UIImage *shownImage = view == nil ? nil :
        MFObservedQQShownImageForView(view);
    NSData *shownData = MFQuickReplyNormalizedAvatarData(shownImage);
    BOOL shownReady = shownData.length > 0;
    BOOL shownChanged = shownReady &&
        (baseline.length == 0 || ![shownData isEqualToData:baseline]);
    return @{
        @"memoryReady": @(memoryData.length > 0),
        @"pathReady": @(pathData.length > 0),
        @"shownImageReady": @(shownReady),
        @"shownImageChanged": @(shownChanged),
    };
}

- (void)sampleQQAvatarViewControlledSpikeForSession:
            (MFPlatformQuickReplySession *)session
                                            recordID:(NSString *)recordID
                                             peerUIN:(NSString *)peerUIN
                                            chatType:(int)chatType
                                   inventoryRevision:(uint64_t)inventoryRevision
                                                view:(UIView *)view
                                            baseline:(NSData *)baseline
                                               stage:(NSString *)stage
                                             delayed:(BOOL)delayed
                                               final:(BOOL)finalSample {
    if (!self.qqAvatarViewSpikeScheduled ||
        self.qqAvatarViewSpikeView != view) {
        return;
    }
    MFPlatformQuickReplySession *current =
        self.sessionsByIdentity[recordID];
    BOOL bindingCurrent = current == session &&
        current.qqAvatarChatType == chatType &&
        [current.qqAvatarPeerUIN isEqualToString:peerUIN];
    BOOL inventoryRevisionMatches = bindingCurrent &&
        current.qqDisplayInventoryRevision == inventoryRevision;
    NSDictionary<NSString *, NSNumber *> *state = bindingCurrent ?
        [self qqAvatarViewSpikeSampleStateForSession:current
                                               view:view
                                           baseline:baseline] :
        @{
            @"memoryReady": @NO,
            @"pathReady": @NO,
            @"shownImageReady": @NO,
            @"shownImageChanged": @NO,
        };
    BOOL memoryReady = [state[@"memoryReady"] boolValue];
    BOOL pathReady = [state[@"pathReady"] boolValue];
    BOOL shownImageReady = [state[@"shownImageReady"] boolValue];
    BOOL shownImageChanged = [state[@"shownImageChanged"] boolValue];
    BOOL sampleSucceeded = bindingCurrent &&
        MFQQAvatarViewSpikeSampleSucceeded(
            memoryReady, pathReady, shownImageReady,
            shownImageChanged, delayed);
    self.qqAvatarViewSpikeSucceeded =
        self.qqAvatarViewSpikeSucceeded || sampleSucceeded;
    NSLog(@"[MeiFlow] qq-avatar-view-spike event=sample source=controlled-offscreen-explicit-load stage=%@ delayed=%d final=%d bindingCurrent=%d inventoryRevisionMatches=%d memoryReady=%d pathReady=%d shownImageReady=%d shownImageChanged=%d sampleSucceeded=%d successAccumulated=%d viewInWindow=%d oneSession=1 offscreen=1 publishedBySpike=0 identityLogged=0 pathLogged=0 avatarBytesLogged=0",
          stage, delayed, finalSample, bindingCurrent,
          inventoryRevisionMatches, memoryReady, pathReady,
          shownImageReady, shownImageChanged, sampleSucceeded,
          self.qqAvatarViewSpikeSucceeded, view.window != nil);
    if (!finalSample) {
        return;
    }
    [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
        clearAssociationForView:view
        kind:MFPlatformQuickReplyHookAssociationKindQQAvatarControlledSpike];
    self.qqAvatarViewSpikeView = nil;
    self.qqAvatarViewSpikeScheduled = NO;
    NSLog(@"[MeiFlow] qq-avatar-view-spike event=completed source=controlled-offscreen-explicit-load success=%d oneSession=1 offscreen=1 publishedBySpike=0 identityLogged=0 pathLogged=0 avatarBytesLogged=0",
          self.qqAvatarViewSpikeSucceeded);
}

- (void)scheduleQQAvatarViewControlledSpikeIfPossible {
    if (MFQQAvatarTemplateCanonicalEvidenceOnly) {
        return;
    }
    Class viewClass = NSClassFromString(MFObservedQQProAvatarViewClass);
    BOOL viewClassReady = viewClass != Nil &&
        [viewClass isSubclassOfClass:UIButton.class];
    BOOL bindReady = [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
        isAdmittedForHookKind:MFPlatformQuickReplyHookKindQQAvatarListBind];
    BOOL loadReady = [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
        isAdmittedForHookKind:MFPlatformQuickReplyHookKindQQAvatarLoad];
    NSArray<MFPlatformQuickReplySession *> *sessions =
        [self.sessionsByIdentity.allValues
            sortedArrayUsingComparator:^NSComparisonResult(
                MFPlatformQuickReplySession *left,
                MFPlatformQuickReplySession *right) {
            if (left.nativeOrder < right.nativeOrder) {
                return NSOrderedAscending;
            }
            if (left.nativeOrder > right.nativeOrder) {
                return NSOrderedDescending;
            }
            return [left.clientRecordID compare:right.clientRecordID];
        }];
    MFPlatformQuickReplySession *target = nil;
    NSDictionary<NSString *, id> *targetContract = nil;
    for (MFPlatformQuickReplySession *candidate in sessions) {
        NSDictionary<NSString *, id> *contract =
            self.qqAvatarViewNaturalLoadContractsByChatType[
                @(candidate.qqAvatarChatType)];
        MFQQAvatarViewSpikeAttemptInput input = {
            .consumed = self.qqAvatarViewSpikeConsumed,
            .scheduled = self.qqAvatarViewSpikeScheduled,
            .avatar_missing = candidate.avatarIsPlaceholder ||
                candidate.avatarData.length == 0,
            .provider_known = candidate.qqAvatarProviderKnown &&
                candidate.qqAvatarProviderIdentity.length > 0 &&
                candidate.qqAvatarPeerUIN.length > 0 &&
                [candidate.qqAvatarProviderIdentity
                    isEqualToString:candidate.qqAvatarPeerUIN] &&
                candidate.qqAvatarProviderType ==
                    [contract[@"type"] longLongValue] &&
                candidate.qqAvatarProviderSize ==
                    [contract[@"size"] longLongValue] &&
                candidate.qqAvatarProviderShape ==
                    [contract[@"shape"] longLongValue] &&
                (candidate.qqAvatarChatType == 1 ||
                 candidate.qqAvatarChatType == 2),
            .bind_contract_ready = bindReady,
            .load_contract_ready = loadReady && contract != nil,
            .view_class_ready = viewClassReady,
            .peer_kind = [contract[@"peerKind"] unsignedIntegerValue],
            .identity_kind =
                [contract[@"identityKind"] unsignedIntegerValue],
            .identity_matches_bound_peer =
                [contract[@"identityMatchesBoundPeer"] boolValue],
            .parameter_template_ready =
                [contract[@"parameterTemplateReady"] boolValue] &&
                [contract[@"parameterTemplate"]
                    isKindOfClass:NSDictionary.class],
        };
        if (!MFQQAvatarViewSpikeShouldAttempt(input)) {
            continue;
        }
        NSDictionary<NSString *, NSNumber *> *initialState =
            [self qqAvatarViewSpikeSampleStateForSession:candidate
                                                   view:nil
                                               baseline:nil];
        if ([initialState[@"memoryReady"] boolValue] ||
            [initialState[@"pathReady"] boolValue]) {
            continue;
        }
        target = candidate;
        targetContract = contract;
        break;
    }
    if (target == nil) {
        return;
    }

    id peerArgument = [target.qqAvatarPeerUIN copy];
    id identityArgument = [target.qqAvatarPeerUIN copy];
    NSDictionary *parameterTemplate =
        [targetContract[@"parameterTemplate"] copy];
    if (peerArgument == nil || identityArgument == nil ||
        targetContract == nil || parameterTemplate == nil) {
        return;
    }

    self.qqAvatarViewSpikeConsumed = YES;
    self.qqAvatarViewSpikeScheduled = YES;
    self.qqAvatarViewSpikeSucceeded = NO;
    UIView *view = nil;
    BOOL exceptionCaught = NO;
    @try {
        id allocated = [viewClass alloc];
        view = [allocated initWithFrame:CGRectMake(0.0, 0.0, 140.0, 140.0)];
    } @catch (__unused NSException *exception) {
        exceptionCaught = YES;
    }
    if (![view isKindOfClass:viewClass] || view.window != nil) {
        self.qqAvatarViewSpikeScheduled = NO;
        NSLog(@"[MeiFlow] qq-avatar-view-spike event=completed source=controlled-offscreen-explicit-load success=0 viewCreated=%d exceptionCaught=%d failureStage=view-create oneSession=1 offscreen=1 publishedBySpike=0 identityLogged=0 pathLogged=0 avatarBytesLogged=0",
              view != nil, exceptionCaught);
        return;
    }
    self.qqAvatarViewSpikeView = view;
    [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
        setAssociationValue:@YES
        forView:view
        kind:MFPlatformQuickReplyHookAssociationKindQQAvatarControlledSpike];

    NSString *recordID = [target.clientRecordID copy];
    NSString *peerUIN = [target.qqAvatarPeerUIN copy];
    int chatType = target.qqAvatarChatType;
    uint64_t inventoryRevision = target.qqDisplayInventoryRevision;
    int64_t type = [targetContract[@"type"] longLongValue];
    int64_t sceneID = [targetContract[@"sceneID"] longLongValue];
    int64_t size = [targetContract[@"size"] longLongValue];
    int64_t shape = [targetContract[@"shape"] longLongValue];
    NSLog(@"[MeiFlow] qq-avatar-view-spike event=attempt source=controlled-offscreen-explicit-load peerKind=%lu identityKind=%lu peerClass=%@ chatType=%d identityMatchesBoundPeer=%d parameterTemplateReady=%d safeScalarTree=%d identityDistinctFromFirst=%d dictionaryEqual=%d keySetEqual=%d valueShapeEqual=%d copyEqual=%d type=%lld sceneID=%lld size=%lld shape=%lld contractReady=1 viewCreated=1 viewInWindow=0 initialMemoryReady=0 initialPathReady=0 oneSession=1 offscreen=1 publishedBySpike=0 parameterKeysLogged=0 parameterValuesLogged=0 identityLogged=0 pathLogged=0 avatarBytesLogged=0",
          (unsigned long)[targetContract[@"peerKind"] unsignedIntegerValue],
          (unsigned long)[targetContract[@"identityKind"]
              unsignedIntegerValue],
          self.qqAvatarViewSpikePeerClassName ?: @"", chatType,
          [targetContract[@"identityMatchesBoundPeer"] boolValue],
          [targetContract[@"parameterTemplateReady"] boolValue],
          [targetContract[@"safeScalarTree"] boolValue],
          [targetContract[@"identityDistinctFromFirst"] boolValue],
          [targetContract[@"dictionaryEqual"] boolValue],
          [targetContract[@"keySetEqual"] boolValue],
          [targetContract[@"valueShapeEqual"] boolValue],
          [targetContract[@"copyEqual"] boolValue],
          (long long)type, (long long)sceneID, (long long)size,
          (long long)shape);
    @try {
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            invokeAdmittedQQAvatarListBindForView:view
            peerUIN:peerArgument chatType:chatType];
    } @catch (__unused NSException *exception) {
        exceptionCaught = YES;
    }
    if (exceptionCaught) {
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            clearAssociationForView:view
            kind:MFPlatformQuickReplyHookAssociationKindQQAvatarControlledSpike];
        self.qqAvatarViewSpikeView = nil;
        self.qqAvatarViewSpikeScheduled = NO;
        NSLog(@"[MeiFlow] qq-avatar-view-spike event=completed source=controlled-offscreen-explicit-load success=0 exceptionCaught=1 failureStage=bind oneSession=1 offscreen=1 publishedBySpike=0 identityLogged=0 pathLogged=0 avatarBytesLogged=0");
        return;
    }

    UIImage *postBindImage = MFObservedQQShownImageForView(view);
    NSData *baseline = MFQuickReplyNormalizedAvatarData(postBindImage);
    @try {
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            invokeAdmittedQQAvatarLoadForView:view
            identity:identityArgument type:type sceneID:sceneID size:size
            shape:shape parameter:parameterTemplate];
    } @catch (__unused NSException *exception) {
        exceptionCaught = YES;
    }
    if (exceptionCaught) {
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            clearAssociationForView:view
            kind:MFPlatformQuickReplyHookAssociationKindQQAvatarControlledSpike];
        self.qqAvatarViewSpikeView = nil;
        self.qqAvatarViewSpikeScheduled = NO;
        NSLog(@"[MeiFlow] qq-avatar-view-spike event=completed source=controlled-offscreen-explicit-load success=0 exceptionCaught=1 failureStage=load oneSession=1 offscreen=1 publishedBySpike=0 identityLogged=0 pathLogged=0 avatarBytesLogged=0");
        return;
    }
    [self sampleQQAvatarViewControlledSpikeForSession:target
                                            recordID:recordID
                                             peerUIN:peerUIN
                                            chatType:chatType
                                   inventoryRevision:inventoryRevision
                                                view:view
                                            baseline:baseline
                                               stage:@"immediate"
                                             delayed:NO
                                               final:NO];
    __weak typeof(self) weakSelf = self;
    __weak MFPlatformQuickReplySession *weakTarget = target;
    __weak UIView *weakView = view;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf sampleQQAvatarViewControlledSpikeForSession:weakTarget
            recordID:recordID peerUIN:peerUIN chatType:chatType
            inventoryRevision:inventoryRevision view:weakView
            baseline:baseline stage:@"next-turn" delayed:YES final:NO];
    });
    struct {
        NSTimeInterval delay;
        __unsafe_unretained NSString *stage;
        BOOL final;
    } samples[] = {
        {0.25, @"250ms", NO},
        {1.0, @"1000ms", NO},
        {2.0, @"2000ms", YES},
    };
    for (NSUInteger index = 0;
         index < sizeof(samples) / sizeof(samples[0]); index += 1) {
        NSTimeInterval delay = samples[index].delay;
        NSString *stage = samples[index].stage;
        BOOL finalSample = samples[index].final;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
            (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf sampleQQAvatarViewControlledSpikeForSession:weakTarget
                recordID:recordID peerUIN:peerUIN chatType:chatType
                inventoryRevision:inventoryRevision view:weakView
                baseline:baseline stage:stage delayed:YES
                final:finalSample];
        });
    }
}
