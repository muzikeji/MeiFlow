- (void)observeQQProductionAvatarNaturalBindForView:(id)view
                                             peerUIN:(id)peerUIN
                                            chatType:(int)chatType {
    if (view == nil || (chatType != 1 && chatType != 2) ||
        ![peerUIN isKindOfClass:NSString.class]) {
        return;
    }
    NSString *peerValue = MFQuickReplyStringFromValue(peerUIN);
    if (peerValue.length == 0) {
        return;
    }
    [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
        setAssociationValue:@{
            @"peerValue": peerValue,
            @"chatType": @(chatType),
        }
        forView:view
        kind:MFPlatformQuickReplyHookAssociationKindQQAvatarNaturalBinding];
}

- (void)observeQQProductionAvatarNaturalLoadForView:(id)view
                                            identity:(id)identity
                                                type:(int64_t)type
                                             sceneID:(int64_t)sceneID
                                                size:(int64_t)size
                                               shape:(int64_t)shape
                                           parameter:(id)parameter {
    NSDictionary<NSString *, id> *binding =
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            associationValueForView:view
            kind:MFPlatformQuickReplyHookAssociationKindQQAvatarNaturalBinding];
    NSString *boundPeer = [binding[@"peerValue"]
        isKindOfClass:NSString.class] ? binding[@"peerValue"] : nil;
    int chatType = [binding[@"chatType"] intValue];
    if (boundPeer.length == 0 || (chatType != 1 && chatType != 2)) {
        return;
    }
    NSString *identityValue = MFQuickReplyStringFromValue(identity);
    BOOL identityMatchesBoundPeer =
        [identity isKindOfClass:NSString.class] &&
        identityValue.length > 0 &&
        [identityValue isEqualToString:boundPeer];
    int64_t expectedType = -1;
    int64_t expectedSceneID = -1;
    int64_t expectedSize = -1;
    int64_t expectedShape = -1;
    BOOL tupleKnown = MFQQAvatarProviderTupleForChatType(
        chatType, &expectedType, &expectedSceneID,
        &expectedSize, &expectedShape);
    BOOL tupleMatches = tupleKnown && type == expectedType &&
        sceneID == expectedSceneID && size == expectedSize &&
        shape == expectedShape;
    BOOL parameterMatches =
        MFQQAvatarParameterMatchesBuilder(chatType, parameter);
    BOOL contractReady = identityMatchesBoundPeer && tupleMatches &&
        parameterMatches;
    NSString *signature = [NSString stringWithFormat:
        @"%d|%d|%lld|%lld|%lld|%lld|%d",
        chatType, identityMatchesBoundPeer, (long long)type,
        (long long)sceneID, (long long)size, (long long)shape,
        parameterMatches];
    if (![self.runtime.qqAvatarNaturalContractSignatures containsObject:signature] &&
        self.runtime.qqAvatarNaturalContractSignatures.count < 32) {
        [self.runtime.qqAvatarNaturalContractSignatures addObject:signature];
        MFVerboseLog(@"[MeiFlow] qq-avatar-loader event=builder-validation chatType=%d identityMatchesBoundPeer=%d tupleMatches=%d parameterMatches=%d contractReady=%d type=%lld sceneID=%lld size=%lld shape=%lld parameterKeysLogged=0 parameterValuesLogged=0 identityLogged=0 peerLogged=0 pathLogged=0 avatarBytesLogged=0",
              chatType, identityMatchesBoundPeer, tupleMatches,
              parameterMatches, contractReady, (long long)type,
              (long long)sceneID, (long long)size, (long long)shape);
    }
    NSNumber *chatTypeKey = @(chatType);
    NSInteger previous =
        [self.runtime.qqAvatarBuilderValidationByChatType[chatTypeKey]
            integerValue];
    if (!contractReady) {
        self.runtime.qqAvatarBuilderValidationByChatType[chatTypeKey] = @(-1);
        if (previous != -1) {
            [self cancelQQProductionAvatarLoadsForChatType:chatType
                                                    reason:@"builder-mismatch"];
        }
        return;
    }
    if (previous != 1) {
        self.runtime.qqAvatarBuilderValidationByChatType[chatTypeKey] = @1;
        for (MFPlatformQuickReplySession *session in
                self.runtime.sessionsByIdentity.allValues) {
            if (session.qqAvatarChatType == chatType &&
                session.avatarIsPlaceholder) {
                session.avatarURLsExhausted = NO;
            }
        }
        [self scheduleQQProductionAvatarLoadsIfPossible];
    }
}

- (void)scheduleQQProductionAvatarLoadsIfPossible {
    if (self.runtime.platform != MFQuickReplyPlatformQQ ||
        UIApplication.sharedApplication.applicationState !=
            UIApplicationStateActive ||
        ![[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            isAdmittedForHookKind:MFPlatformQuickReplyHookKindQQAvatarListBind] ||
        ![[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            isAdmittedForHookKind:MFPlatformQuickReplyHookKindQQAvatarLoad]) {
        return;
    }
    Class viewClass = NSClassFromString(MFObservedQQProAvatarViewClass);
    if (viewClass == Nil ||
        ![viewClass isSubclassOfClass:UIButton.class]) {
        return;
    }
    NSArray<MFPlatformQuickReplySession *> *sessions =
        [self.runtime.sessionsByIdentity.allValues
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
    NSUInteger admitted = 0;
    for (MFPlatformQuickReplySession *session in sessions) {
        int64_t expectedType = -1;
        int64_t sceneID = -1;
        int64_t expectedSize = -1;
        int64_t expectedShape = -1;
        BOOL tupleKnown = MFQQAvatarProviderTupleForChatType(
            session.qqAvatarChatType, &expectedType, &sceneID,
            &expectedSize, &expectedShape);
        NSInteger validation =
            [self.runtime.qqAvatarBuilderValidationByChatType[
                @(session.qqAvatarChatType)] integerValue];
        BOOL ready = session.avatarIsPlaceholder &&
            !session.avatarURLsExhausted && session.qqAvatarProviderKnown &&
            session.qqAvatarProviderIdentity.length > 0 &&
            session.qqAvatarPeerUIN.length > 0 &&
            [session.qqAvatarProviderIdentity
                isEqualToString:session.qqAvatarPeerUIN] &&
            tupleKnown && session.qqAvatarProviderType == expectedType &&
            session.qqAvatarProviderSize == expectedSize &&
            session.qqAvatarProviderShape == expectedShape &&
            validation >= 0 &&
            MFQQAvatarParameterForChatType(
                session.qqAvatarChatType) != nil;
        if (!ready) {
            continue;
        }
        NSUInteger activeBefore = self.runtime.activeAvatarLoadCount;
        NSUInteger queuedBefore = self.runtime.avatarLoadQueue.count;
        [self.runtime enqueueAvatarLoadForSession:session];
        admitted += self.runtime.activeAvatarLoadCount > activeBefore ||
            self.runtime.avatarLoadQueue.count > queuedBefore;
    }
    if (admitted > 0) {
        MFVerboseLog(@"[MeiFlow] qq-avatar-loader event=scheduled admitted=%lu activeAvatarLoads=%lu queuedAvatarLoads=%lu maximumConcurrent=4 builderVersionRead=0 parameterKeysLogged=0 parameterValuesLogged=0 identityLogged=0 avatarBytesLogged=0",
              (unsigned long)admitted,
              (unsigned long)self.runtime.activeAvatarLoadCount,
              (unsigned long)self.runtime.avatarLoadQueue.count);
    }
}

- (void)cancelQQProductionAvatarLoadsForChatType:(int)chatType
                                          reason:(NSString *)reason {
    NSUInteger activeCancelled = 0;
    for (NSString *identity in
            self.runtime.qqAvatarLoadTasksByIdentity.allKeys.copy) {
        MFQQProductionAvatarLoadTask *task =
            self.runtime.qqAvatarLoadTasksByIdentity[identity];
        if (task.chatType != chatType) {
            continue;
        }
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            clearAssociationForView:task.view
            kind:MFPlatformQuickReplyHookAssociationKindQQAvatarProductionLoad];
        [self.runtime.qqAvatarLoadTasksByIdentity removeObjectForKey:identity];
        [self.runtime.nativeAvatarCaptureViews removeObjectForKey:identity];
        [self.runtime.activeQQAvatarIdentities removeObject:identity];
        if (self.runtime.activeAvatarLoadCount > 0) {
            self.runtime.activeAvatarLoadCount -= 1;
        }
        activeCancelled += 1;
    }
    NSIndexSet *queuedIndexes = [self.runtime.avatarLoadQueue
        indexesOfObjectsPassingTest:^BOOL(
            MFPlatformQuickReplySession *session,
            __unused NSUInteger index,
            __unused BOOL *stop) {
            return session.qqAvatarChatType == chatType;
        }];
    NSArray<MFPlatformQuickReplySession *> *queued =
        [self.runtime.avatarLoadQueue objectsAtIndexes:queuedIndexes];
    for (MFPlatformQuickReplySession *session in queued) {
        [self.runtime.queuedAvatarIdentities removeObject:session.identity];
        session.avatarURLsExhausted = YES;
    }
    [self.runtime.avatarLoadQueue removeObjectsAtIndexes:queuedIndexes];
    NSLog(@"[MeiFlow] qq-avatar-loader event=cancelled chatType=%d reason=%@ activeCancelled=%lu queuedCancelled=%lu activeAvatarLoads=%lu queuedAvatarLoads=%lu maximumConcurrent=4 parameterKeysLogged=0 parameterValuesLogged=0 identityLogged=0 avatarBytesLogged=0",
          chatType, reason, (unsigned long)activeCancelled,
          (unsigned long)queued.count,
          (unsigned long)self.runtime.activeAvatarLoadCount,
          (unsigned long)self.runtime.avatarLoadQueue.count);
    [self.runtime drainAvatarLoadQueue];
}

- (void)startQQProductionAvatarLoadForSession:
            (MFPlatformQuickReplySession *)session {
    Class viewClass = NSClassFromString(MFObservedQQProAvatarViewClass);
    int64_t providerType = -1;
    int64_t sceneID = -1;
    int64_t providerSize = -1;
    int64_t providerShape = -1;
    NSDictionary *parameter = MFQQAvatarParameterForChatType(
        session.qqAvatarChatType);
    NSInteger validation =
        [self.runtime.qqAvatarBuilderValidationByChatType[
            @(session.qqAvatarChatType)] integerValue];
    BOOL tupleKnown = MFQQAvatarProviderTupleForChatType(
        session.qqAvatarChatType, &providerType, &sceneID,
        &providerSize, &providerShape);
    BOOL ready = session != nil && session.avatarIsPlaceholder &&
        self.runtime.sessionsByIdentity[session.identity] == session &&
        viewClass != Nil && [viewClass isSubclassOfClass:UIButton.class] &&
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            isAdmittedForHookKind:MFPlatformQuickReplyHookKindQQAvatarListBind] &&
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            isAdmittedForHookKind:MFPlatformQuickReplyHookKindQQAvatarLoad] && tupleKnown &&
        parameter != nil && validation >= 0 &&
        session.qqAvatarProviderIdentity.length > 0 &&
        [session.qqAvatarProviderIdentity
            isEqualToString:session.qqAvatarPeerUIN] &&
        session.qqAvatarProviderType == providerType &&
        session.qqAvatarProviderSize == providerSize &&
        session.qqAvatarProviderShape == providerShape &&
        self.runtime.qqAvatarLoadTasksByIdentity[session.identity] == nil;
    if (!ready) {
        session.avatarURLsExhausted = YES;
        [self.runtime drainAvatarLoadQueue];
        return;
    }
    UIView *view = nil;
    @try {
        id allocated = [viewClass alloc];
        view = [allocated initWithFrame:
            CGRectMake(0.0, 0.0, 140.0, 140.0)];
    } @catch (__unused NSException *exception) {
        view = nil;
    }
    if (![view isKindOfClass:viewClass] || view.window != nil) {
        session.avatarURLsExhausted = YES;
        [self.runtime drainAvatarLoadQueue];
        return;
    }
    MFQQProductionAvatarLoadTask *task =
        [MFQQProductionAvatarLoadTask new];
    task.identity = [session.identity copy];
    task.clientRecordID = [session.clientRecordID copy];
    task.peerUIN = [session.qqAvatarPeerUIN copy];
    task.chatType = session.qqAvatarChatType;
    task.providerType = providerType;
    task.providerSize = providerSize;
    task.providerShape = providerShape;
    task.loadGeneration = self.runtime.avatarLoadGeneration;
    task.view = view;
    task.startedAt = [NSDate date];
    self.runtime.qqAvatarLoadTasksByIdentity[task.identity] = task;
    self.runtime.nativeAvatarCaptureViews[task.identity] = view;
    [self.runtime.activeQQAvatarIdentities addObject:task.identity];
    self.runtime.activeAvatarLoadCount += 1;
    [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
        setAssociationValue:@YES
        forView:view
        kind:MFPlatformQuickReplyHookAssociationKindQQAvatarProductionLoad];
    BOOL exceptionCaught = NO;
    @try {
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            invokeAdmittedQQAvatarListBindForView:view
            peerUIN:task.peerUIN chatType:task.chatType];
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            invokeAdmittedQQAvatarLoadForView:view
            identity:task.peerUIN type:providerType sceneID:sceneID
            size:providerSize shape:providerShape parameter:parameter];
    } @catch (__unused NSException *exception) {
        exceptionCaught = YES;
    }
    MFVerboseLog(@"[MeiFlow] qq-avatar-loader event=started chatType=%d exceptionCaught=%d activeAvatarLoads=%lu queuedAvatarLoads=%lu maximumConcurrent=4 offscreen=1 viewInWindow=%d builderValidation=%ld parameterKeysLogged=0 parameterValuesLogged=0 identityLogged=0 avatarBytesLogged=0",
          task.chatType, exceptionCaught,
          (unsigned long)self.runtime.activeAvatarLoadCount,
          (unsigned long)self.runtime.avatarLoadQueue.count,
          view.window != nil, (long)validation);
    if (exceptionCaught) {
        [self finishQQProductionAvatarLoadTask:task
                                    avatarData:nil reason:@"exception"];
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [self pollQQProductionAvatarLoadTask:task];
    });
}

- (void)pollQQProductionAvatarLoadTask:
            (MFQQProductionAvatarLoadTask *)task {
    if (task == nil ||
        self.runtime.qqAvatarLoadTasksByIdentity[task.identity] != task) {
        return;
    }
    MFPlatformQuickReplySession *session =
        self.runtime.sessionsByIdentity[task.identity];
    NSInteger validation =
        [self.runtime.qqAvatarBuilderValidationByChatType[
            @(task.chatType)] integerValue];
    BOOL bindingCurrent = session != nil &&
        [session.clientRecordID isEqualToString:task.clientRecordID] &&
        session.qqAvatarChatType == task.chatType &&
        [session.qqAvatarPeerUIN isEqualToString:task.peerUIN] &&
        session.qqAvatarProviderType == task.providerType &&
        session.qqAvatarProviderSize == task.providerSize &&
        session.qqAvatarProviderShape == task.providerShape;
    if (task.loadGeneration != self.runtime.avatarLoadGeneration ||
        validation < 0 || !bindingCurrent ||
        UIApplication.sharedApplication.applicationState !=
            UIApplicationStateActive) {
        [self finishQQProductionAvatarLoadTask:task
                                    avatarData:nil reason:@"stale"];
        return;
    }
    if (!session.avatarIsPlaceholder && session.avatarData.length > 0) {
        [self finishQQProductionAvatarLoadTask:task
                                    avatarData:session.avatarData
                                        reason:@"inventory-ready"];
        return;
    }
    MFQQDisplayCapabilityRegistry *capabilities = self.runtime.qqDisplayCapabilities;
    Class serviceClass = NSClassFromString(MFObservedQQProAvatarServiceClass);
    id memoryImage = MFQQDisplayInvokeAvatarValue(
        serviceClass,
        NSSelectorFromString(
            @"loadAvatarImageInMemoryWithIdentity:type:size:shape:"),
        [capabilities implementationForCapability:
            MFQQDisplayCapabilityAvatarMemory],
        task.peerUIN, task.providerType,
        task.providerSize, task.providerShape);
    NSData *avatarData = [memoryImage isKindOfClass:UIImage.class] ?
        MFQuickReplyNormalizedAvatarData(memoryImage) : nil;
    NSString *source = avatarData.length > 0 ? @"memory" : nil;
    if (avatarData.length == 0) {
        id path = MFQQDisplayInvokeAvatarValue(
            serviceClass,
            NSSelectorFromString(
                @"getAvatarPathWithIdentity:type:size:shape:"),
            [capabilities implementationForCapability:
                MFQQDisplayCapabilityAvatarPathProvider],
            task.peerUIN, task.providerType,
            task.providerSize, task.providerShape);
        avatarData = MFQuickReplyAvatarDataFromLocalPath(path);
        source = avatarData.length > 0 ? @"path" : nil;
    }
    if (avatarData.length > 0) {
        [self finishQQProductionAvatarLoadTask:task
                                    avatarData:avatarData
                                        reason:source];
        return;
    }
    NSTimeInterval elapsed = [[NSDate date]
        timeIntervalSinceDate:task.startedAt];
    if (elapsed >= MFQQProductionAvatarTimeout) {
        [self finishQQProductionAvatarLoadTask:task
                                    avatarData:nil reason:@"timeout"];
        return;
    }
    task.pollCount += 1;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFQQProductionAvatarPollInterval * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        [self pollQQProductionAvatarLoadTask:task];
    });
}

- (void)finishQQProductionAvatarLoadTask:
            (MFQQProductionAvatarLoadTask *)task
                                avatarData:(NSData *)avatarData
                                    reason:(NSString *)reason {
    if (task == nil ||
        self.runtime.qqAvatarLoadTasksByIdentity[task.identity] != task) {
        return;
    }
    [self.runtime.qqAvatarLoadTasksByIdentity removeObjectForKey:task.identity];
    [self.runtime.nativeAvatarCaptureViews removeObjectForKey:task.identity];
    [self.runtime.activeQQAvatarIdentities removeObject:task.identity];
    [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
        clearAssociationForView:task.view
        kind:MFPlatformQuickReplyHookAssociationKindQQAvatarProductionLoad];
    if (self.runtime.activeAvatarLoadCount > 0) {
        self.runtime.activeAvatarLoadCount -= 1;
    }
    MFPlatformQuickReplySession *session =
        self.runtime.sessionsByIdentity[task.identity];
    BOOL bindingCurrent = session != nil &&
        [session.clientRecordID isEqualToString:task.clientRecordID] &&
        session.qqAvatarChatType == task.chatType &&
        [session.qqAvatarPeerUIN isEqualToString:task.peerUIN];
    BOOL success = bindingCurrent && avatarData.length > 0 &&
        avatarData.length <= MFQuickReplyAvatarByteLimit;
    if (success) {
        session.avatarData = avatarData;
        session.avatarIsPlaceholder = NO;
        session.avatarURLsExhausted = NO;
        [self.runtime scheduleAvatarRepublish];
    } else if (bindingCurrent && session.avatarIsPlaceholder) {
        session.avatarURLsExhausted = YES;
    }
    MFVerboseLog(@"[MeiFlow] qq-avatar-loader event=completed chatType=%d success=%d reason=%@ polls=%lu activeAvatarLoads=%lu queuedAvatarLoads=%lu maximumConcurrent=4 bindingCurrent=%d parameterKeysLogged=0 parameterValuesLogged=0 identityLogged=0 avatarBytesLogged=0",
          task.chatType, success, reason,
          (unsigned long)task.pollCount,
          (unsigned long)self.runtime.activeAvatarLoadCount,
          (unsigned long)self.runtime.avatarLoadQueue.count, bindingCurrent);
    [self.runtime drainAvatarLoadQueue];
}
