- (BOOL)installQQNotificationIdentityHandler {
    if (self.runtime.platform != MFQuickReplyPlatformQQ) {
        return NO;
    }
    __weak typeof(self) weakSelf = self;
    return [MFPlatformQuickReplyTransport
        setClientNotificationIdentityHandler:^(
            NSData *challengeKey,
            NSArray<NSData *> *candidateTokens,
            MFPlatformQuickReplyClientNotificationIdentityCompletion
                completion) {
            typeof(self) strongSelf = weakSelf;
            if (strongSelf == nil ||
                !strongSelf.runtime.liveDisplayHasCompletedPublication) {
                completion(nil, @"not-ready");
                return;
            }
            NSMutableArray<NSDictionary<NSString *, id> *> *records =
                [NSMutableArray array];
            NSMutableDictionary<NSString *, NSNumber *>
                *chatTypesByClientRecordID = [NSMutableDictionary dictionary];
            NSMutableDictionary<NSNumber *, NSNumber *> *firstLengthCounts =
                [NSMutableDictionary dictionary];
            NSMutableDictionary<NSNumber *, NSNumber *> *secondLengthCounts =
                [NSMutableDictionary dictionary];
            NSMutableDictionary<NSNumber *, NSNumber *> *allLengthCounts =
                [NSMutableDictionary dictionary];
            NSUInteger identityCandidateCount = 0;
            for (MFPlatformQuickReplySession *session in
                    strongSelf.runtime.sessionsByHandle.allValues) {
                if (session.qqDisplayInventoryRevision !=
                        strongSelf.qqDisplayInventoryRevision ||
                    session.clientRecordID.length != 36 ||
                    session.notificationIdentityCandidates.count == 0) {
                    continue;
                }
                [records addObject:@{
                    @"clientRecordID": session.clientRecordID,
                    @"identityCandidates":
                        session.notificationIdentityCandidates
                }];
                chatTypesByClientRecordID[session.clientRecordID] =
                    @(session.qqAvatarChatType);
                NSArray<NSString *> *identities =
                    session.notificationIdentityCandidates;
                NSNumber *firstLength = @(identities.firstObject.length);
                firstLengthCounts[firstLength] = @(
                    firstLengthCounts[firstLength].unsignedIntegerValue + 1);
                if (identities.count > 1) {
                    NSNumber *secondLength = @(identities[1].length);
                    secondLengthCounts[secondLength] = @(
                        secondLengthCounts[secondLength]
                            .unsignedIntegerValue + 1);
                }
                for (NSString *identity in identities) {
                    NSNumber *length = @(identity.length);
                    allLengthCounts[length] = @(
                        allLengthCounts[length].unsignedIntegerValue + 1);
                    identityCandidateCount += 1;
                }
            }
            NSString *reason = nil;
            NSString *recordID =
                MFNotificationIdentityResolveUniqueClientRecordID(
                    challengeKey, candidateTokens, records,
                    strongSelf.runtime.bundleIdentifier, &reason);
            MFQQNotificationIdentityActivationDecision *decision =
                MFQQNotificationIdentityActivationPolicyDecision(
                    recordID,
                    reason ?: @"not-ready",
                    chatTypesByClientRecordID);
            NSLog(@"[MeiFlow] qq-notification-identity event=resolution-result currentRecords=%lu identityCandidates=%lu challengeTokens=%lu allCandidateLengthCounts=%@ firstCandidateLengthCounts=%@ secondCandidateLengthCounts=%@ resolverMatched=%d activationAllowed=%d matchedC2C=%d matchedGroup=%d reason=%@ candidateValuesLogged=0 identityLogged=0 recordIDLogged=0 tokenLogged=0",
                  (unsigned long)records.count,
                  (unsigned long)identityCandidateCount,
                  (unsigned long)candidateTokens.count,
                  allLengthCounts,
                  firstLengthCounts,
                  secondLengthCounts,
                  recordID.length > 0,
                  decision.activationAllowed,
                  decision.matchedC2C,
                  decision.matchedGroup,
                  decision.reasonCode);
            completion(decision.clientRecordID, decision.reasonCode);
        }];
}

- (BOOL)qqListContextFromController:(UIViewController *)controller
                               part:(id *)partOut
                           contacts:(NSArray **)contactsOut
                           indexMap:(NSDictionary **)indexMapOut
                         collection:(UICollectionView **)collectionOut {
    Class controllerClass = NSClassFromString(
        MFObservedQQRecentControllerClass);
    Class partClass = NSClassFromString(MFObservedQQListPartClass);
    NSDictionary<NSString *, id> *partGetterSnapshot =
        MFABIContractMetadataSnapshot(
            MFObservedQQRecentControllerClass, @"msgListViewPart", NO,
            MFObservedQQRecentControllerClass, @"@16@0:8", 2, @"QQ",
            @(MFObservedQQListPartOffset));
    BOOL partGetterContract = [partGetterSnapshot[@"contract"] boolValue];
    id part = MFObservedInvokeObjectGetter(
        controller, controllerClass, @"msgListViewPart", @"QQ",
        MFObservedQQListPartOffset);
    NSArray *contacts = MFObservedInvokeObjectGetter(
        part, partClass, @"sessionRawData", @"QQ",
        MFObservedQQSessionRawDataOffset);
    NSDictionary *indexMap = MFObservedInvokeObjectGetter(
        part, partClass, @"sessionIndexMap", @"QQ",
        MFObservedQQSessionIndexMapOffset);
    id view = MFObservedInvokeObjectGetter(
        part, partClass, @"view", @"QQ",
        MFObservedQQListPartViewOffset);
    UICollectionView *collection =
        [view isKindOfClass:UICollectionView.class] ? view : nil;
    BOOL ready = [controller isKindOfClass:controllerClass] &&
        [part isKindOfClass:partClass] &&
        [contacts isKindOfClass:NSArray.class] && contacts.count > 0 &&
        contacts.count <= MFObservedMaximumSessions &&
        [indexMap isKindOfClass:NSDictionary.class] &&
        indexMap.count > 0 && collection != nil &&
        collection.delegate != nil &&
        (id)collection.dataSource == (id)collection.delegate &&
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            isAdmittedForHookKind:
                MFPlatformQuickReplyHookKindQQCollectionSelection];
    MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-list-context ready=%d partGetterContract=%d controllerKind=%d partKind=%d partPresent=%d partRuntimeClass=%@ expectedPartClassAvailable=%d partExact=%d rawDataPresent=%d rawDataRuntimeClass=%@ contactsArray=%d rawCount=%lu indexMapPresent=%d indexMapRuntimeClass=%@ indexMapDictionary=%d indexMapCount=%lu partViewPresent=%d partViewRuntimeClass=%@ collectionPresent=%d delegateSame=%d selectionReady=%d shapeOnly=1 existingProductionGetterResultsOnly=1 diagnosticPrivateInvocation=0 diagnosticGetterInvoked=0 objectAddressLogged=0 identityRead=0 identityLogged=0 nicknameLogged=0 avatarBytesLogged=0 URLLogged=0 pathLogged=0 fullPathLogged=0 contentCaptured=0 navigationMutated=0",
          ready,
          partGetterContract,
          [controller isKindOfClass:controllerClass],
          [part isKindOfClass:partClass],
          part != nil,
          part == nil ? @"" : NSStringFromClass(object_getClass(part)),
          partClass != Nil,
          part != nil && partClass != Nil && object_getClass(part) == partClass,
          contacts != nil,
          contacts == nil ? @"" : NSStringFromClass(object_getClass(contacts)),
          [contacts isKindOfClass:NSArray.class],
          (unsigned long)contacts.count,
          indexMap != nil,
          indexMap == nil ? @"" : NSStringFromClass(object_getClass(indexMap)),
          [indexMap isKindOfClass:NSDictionary.class],
          (unsigned long)indexMap.count,
          view != nil,
          view == nil ? @"" : NSStringFromClass(object_getClass(view)),
          collection != nil,
          collection != nil &&
            (id)collection.dataSource == (id)collection.delegate,
          [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
              isAdmittedForHookKind:
                  MFPlatformQuickReplyHookKindQQCollectionSelection]);
    if (!ready) {
        return NO;
    }
    self.runtime.latestQQListPart = part;
    self.runtime.latestQQCollection = collection;
    if (partOut != NULL) {
        *partOut = part;
    }
    if (contactsOut != NULL) {
        *contactsOut = contacts;
    }
    if (indexMapOut != NULL) {
        *indexMapOut = indexMap;
    }
    if (collectionOut != NULL) {
        *collectionOut = collection;
    }
    return YES;
}

- (NSIndexPath *)qqIndexPathForContact:(id)contact
                              contacts:(NSArray *)contacts
                              indexMap:(NSDictionary *)indexMap
                            collection:(UICollectionView *)collection
                          mapValueKind:(NSUInteger *)mapValueKindOut {
    NSString *identity = MFObservedQQIdentityFromCurrentContact(contact);
    id diffIdentifier =
        MFObservedQQDiffIdentifierFromCurrentContact(contact);
    NSArray<NSString *> *identityParts =
        [identity componentsSeparatedByString:@"|"];
    NSMutableArray *keys = [NSMutableArray array];
    if ([contact conformsToProtocol:@protocol(NSCopying)]) {
        [keys addObject:contact];
    }
    if (diffIdentifier != nil) {
        [keys addObject:diffIdentifier];
    }
    Class contactClass = NSClassFromString(MFObservedQQCurrentContactClass);
    id nativeIdentifier = MFObservedInvokeObjectGetter(
        contact, contactClass, @"id", @"QQ", MFObservedQQCurrentIDOffset);
    if ([nativeIdentifier conformsToProtocol:@protocol(NSCopying)]) {
        [keys addObject:nativeIdentifier];
    }
    uint64_t contactID = 0;
    if (MFObservedInvokeUnsignedIntegerGetterWithTypes(
            contact, contactClass, @"contactId", "Q16@0:8", @"QQ",
            MFObservedQQCurrentContactIDOffset, &contactID) &&
        contactID > 0) {
        [keys addObject:@(contactID)];
        [keys addObject:[NSString stringWithFormat:@"%llu",
            (unsigned long long)contactID]];
    }
    if (identityParts.count == 4) {
        [keys addObject:identityParts[2]];
        [keys addObject:identityParts[3]];
    }
    NSIndexPath *resolved = nil;
    NSUInteger resolvedKind = 0;
    for (id key in keys) {
        id mapped = indexMap[key];
        NSIndexPath *candidate = nil;
        NSUInteger candidateKind = 0;
        if ([mapped isKindOfClass:NSIndexPath.class]) {
            candidate = mapped;
            candidateKind = 1;
        } else if ([mapped isKindOfClass:NSNumber.class] &&
                   CFGetTypeID((__bridge CFTypeRef)mapped) !=
                       CFBooleanGetTypeID() &&
                   !CFNumberIsFloatType((__bridge CFNumberRef)mapped)) {
            NSInteger row = [mapped integerValue];
            NSInteger section = NSNotFound;
            for (NSInteger candidateSection = 0;
                 candidateSection < collection.numberOfSections;
                 candidateSection += 1) {
                if ([collection numberOfItemsInSection:candidateSection] ==
                        (NSInteger)contacts.count) {
                    if (section != NSNotFound) {
                        section = NSNotFound;
                        break;
                    }
                    section = candidateSection;
                }
            }
            if (row >= 0 && section != NSNotFound) {
                candidate = [NSIndexPath indexPathForItem:row
                                                inSection:section];
                candidateKind = 2;
            }
        }
        if (candidate == nil || candidate.section < 0 ||
            candidate.item < 0 ||
            candidate.section >= collection.numberOfSections ||
            candidate.item >=
                [collection numberOfItemsInSection:candidate.section]) {
            continue;
        }
        if (resolved != nil && ![resolved isEqual:candidate]) {
            return nil;
        }
        resolved = candidate;
        resolvedKind = candidateKind;
    }
    if (resolved != nil && mapValueKindOut != NULL) {
        *mapValueKindOut = resolvedKind;
    }
    return resolved;
}

- (BOOL)refreshQQInventoryFromController:(UIViewController *)controller {
    id part = nil;
    NSArray *contacts = nil;
    NSDictionary *indexMap = nil;
    UICollectionView *collection = nil;
    if (![self qqListContextFromController:controller
                                      part:&part
                                  contacts:&contacts
                                  indexMap:&indexMap
                                collection:&collection]) {
        MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-inventory-bound ready=0 rawCount=0 accepted=0 uniqueRowCount=0 indexPathValues=0 numberValues=0 localAvatarCount=0 failClosed=1 identityLogged=0 avatarBytesLogged=0");
        return NO;
    }
    Class contactClass = NSClassFromString(MFObservedQQCurrentContactClass);
    NSMutableArray<NSDictionary *> *candidates = [NSMutableArray array];
    NSMutableSet<NSString *> *identities = [NSMutableSet set];
    NSMutableSet<NSIndexPath *> *rows = [NSMutableSet set];
    NSUInteger indexPathValues = 0;
    NSUInteger numberValues = 0;
    NSUInteger localAvatarCount = 0;
    NSUInteger visibleAvatarCount = 0;
    NSUInteger remoteAvatarCandidateCount = 0;
    NSUInteger nativeAvatarBindingCount = 0;
    NSUInteger unsupportedClassCount = 0;
    NSUInteger invalidIdentityCount = 0;
    NSUInteger invalidRowCount = 0;
    NSUInteger duplicateCount = 0;
    BOOL invalid = NO;
    for (id contact in contacts) {
        if (![contact isKindOfClass:contactClass]) {
            unsupportedClassCount += 1;
            continue;
        }
        NSString *identity =
            MFObservedQQIdentityFromCurrentContact(contact);
        if (identity.length == 0) {
            invalidIdentityCount += 1;
            continue;
        }
        NSUInteger mapValueKind = 0;
        NSIndexPath *indexPath = [self qqIndexPathForContact:contact
                                                   contacts:contacts
                                                   indexMap:indexMap
                                                 collection:collection
                                               mapValueKind:&mapValueKind];
        if (indexPath == nil) {
            invalidRowCount += 1;
            invalid = YES;
            break;
        }
        if ([identities containsObject:identity] ||
            [rows containsObject:indexPath]) {
            duplicateCount += 1;
            invalid = YES;
            break;
        }
        [identities addObject:identity];
        [rows addObject:indexPath];
        indexPathValues += mapValueKind == 1;
        numberValues += mapValueKind == 2;
        NSData *avatarData =
            MFObservedQQAvatarFromCurrentContact(contact);
        BOOL avatarIsReal = avatarData.length > 0;
        if (avatarData.length > 0) {
            localAvatarCount += 1;
        } else {
            UICollectionViewCell *cell =
                [collection cellForItemAtIndexPath:indexPath];
            avatarData = MFObservedAvatarDataFromView(cell, @"qq");
            avatarIsReal = avatarData.length > 0;
            visibleAvatarCount += avatarIsReal;
        }
        NSString *avatarURL =
            MFObservedQQAvatarURLFromCurrentContact(contact);
        int64_t unreadCount = 0;
        BOOL unreadKnown = MFObservedInvokeSignedIntegerGetter(
            contact, contactClass, @"unreadCnt", "q16@0:8", @"QQ",
            MFObservedQQUnreadCountOffset, &unreadCount);
        remoteAvatarCandidateCount += avatarURL.length > 0;
        [candidates addObject:@{
            @"identity": identity,
            @"nickname": MFObservedQQNicknameFromCurrentContact(contact),
            @"avatarData": avatarData ?: NSNull.null,
            @"avatarIsReal": @(avatarIsReal),
            @"avatarURLs": avatarURL.length > 0 ?
                @[avatarURL] : NSNull.null,
            @"contact": contact,
            @"indexPath": indexPath,
            @"unreadKnown": @(unreadKnown),
            @"hasUnread": @(unreadKnown && unreadCount > 0)
        }];
    }
    BOOL complete = !invalid && candidates.count > 0 &&
        candidates.count == identities.count &&
        candidates.count == rows.count;
    if (!complete) {
        [self.runtime.sessionsByIdentity removeAllObjects];
        [self.runtime.sessionsByHandle removeAllObjects];
    } else {
        NSArray<NSDictionary *> *nativeCandidates =
            [candidates sortedArrayUsingComparator:^NSComparisonResult(
                NSDictionary *left, NSDictionary *right) {
                return [left[@"indexPath"] compare:right[@"indexPath"]];
            }];
        NSUInteger nativeOrder = 0;
        for (NSDictionary *candidate in nativeCandidates) {
            NSString *identity = candidate[@"identity"];
            MFPlatformQuickReplySession *session = [self.runtime upsertIdentity:identity
                nickname:candidate[@"nickname"]
                avatarData:[candidate[@"avatarData"]
                    isKindOfClass:NSData.class] ?
                        candidate[@"avatarData"] : nil
                realAvatar:[candidate[@"avatarIsReal"] boolValue]];
            session.nativeAnchor = candidate[@"contact"];
            session.connectorAnchor = part;
            session.listController = controller;
            session.listIndexPath = candidate[@"indexPath"];
            session.nativeOrder = nativeOrder++;
            session.nativeOrderKnown = YES;
            if ([candidate[@"unreadKnown"] boolValue] &&
                (!session.unreadStateKnown ||
                 session.opaqueHandle.length == 0)) {
                session.unreadStateKnown = YES;
                session.hasUnread = [candidate[@"hasUnread"] boolValue];
            }
            NSString *peerUIN = nil;
            int chatType = -1;
            session.qqAvatarBindingKnown =
                MFObservedQQAvatarBindingFromCurrentContact(
                    candidate[@"contact"], &peerUIN, &chatType);
            session.qqAvatarPeerUIN = session.qqAvatarBindingKnown ?
                peerUIN : nil;
            session.qqAvatarChatType = session.qqAvatarBindingKnown ?
                chatType : -1;
            session.qqAvatarProviderKnown = NO;
            session.qqAvatarProviderIdentity = nil;
            if (session.qqAvatarBindingKnown &&
                (chatType == 1 || chatType == 2)) {
                session.qqAvatarProviderIdentity = peerUIN;
                session.qqAvatarProviderType = chatType == 1 ? 1 : 4;
                session.qqAvatarProviderSize = 140;
                session.qqAvatarProviderShape = 0;
                session.qqAvatarProviderKnown = YES;
            } else if (session.qqAvatarBindingKnown) {
                NSString *bindingKey = [NSString stringWithFormat:@"%d|%@",
                    chatType, peerUIN ?: @""];
                NSDictionary<NSString *, id> *observedProvider =
                    self.qqObservedAvatarProvidersByBinding[bindingKey];
                NSString *providerIdentity =
                    [observedProvider[@"identity"] isKindOfClass:
                        NSString.class] ? observedProvider[@"identity"] : nil;
                if (providerIdentity.length > 0) {
                    session.qqAvatarProviderIdentity = providerIdentity;
                    session.qqAvatarProviderType =
                        [observedProvider[@"type"] longLongValue];
                    session.qqAvatarProviderSize =
                        [observedProvider[@"size"] longLongValue];
                    session.qqAvatarProviderShape =
                        [observedProvider[@"shape"] longLongValue];
                    session.qqAvatarProviderKnown = YES;
                }
            }
            nativeAvatarBindingCount += session.qqAvatarBindingKnown;
            [self.runtime scheduleAvatarLoadForSession:session
                                    URLStrings:[candidate[@"avatarURLs"]
                                         isKindOfClass:NSArray.class] ?
                                             candidate[@"avatarURLs"] : nil];
        }
        for (NSString *identity in self.runtime.sessionsByIdentity.allKeys.copy) {
            if (![identities containsObject:identity]) {
                [self.runtime.sessionsByIdentity removeObjectForKey:identity];
            }
        }
    }
    id firstKey = indexMap.allKeys.firstObject;
    id firstValue = indexMap.allValues.firstObject;
    MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-inventory-bound ready=%d rawCount=%lu accepted=%lu uniqueRowCount=%lu indexPathValues=%lu numberValues=%lu localAvatarCount=%lu visibleAvatarCount=%lu remoteAvatarCandidateCount=%lu nativeAvatarBindingCount=%lu avatarDiagnosticBindAdmitted=%d avatarDiagnosticLoadAdmitted=%d unsupportedClassCount=%lu invalidIdentityCount=%lu invalidRowCount=%lu duplicateCount=%lu mapKeyClass=%@ mapValueClass=%@ failClosed=%d identityLogged=0 avatarBytesLogged=0",
          complete,
          (unsigned long)contacts.count,
          (unsigned long)candidates.count,
          (unsigned long)rows.count,
          (unsigned long)indexPathValues,
          (unsigned long)numberValues,
          (unsigned long)localAvatarCount,
          (unsigned long)visibleAvatarCount,
          (unsigned long)remoteAvatarCandidateCount,
          (unsigned long)nativeAvatarBindingCount,
          [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
              isAdmittedForHookKind:
                  MFPlatformQuickReplyHookKindQQAvatarListBind],
          [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
              isAdmittedForHookKind:
                  MFPlatformQuickReplyHookKindQQAvatarLoad],
          (unsigned long)unsupportedClassCount,
          (unsigned long)invalidIdentityCount,
          (unsigned long)invalidRowCount,
          (unsigned long)duplicateCount,
          firstKey == nil ? @"" : NSStringFromClass([firstKey class]),
          firstValue == nil ? @"" : NSStringFromClass([firstValue class]),
          !complete);
    return complete;
}

// "My Computer" is a fixed entry of QQ: no account number (its row reports
// 0), no name of its own in the list data and no avatar file. Its UID is the
// value its open chat and its route are matched by; the name and the icon are
// supplied here.
- (void)applyQQDataLineValuesToSession:(MFPlatformQuickReplySession *)session
                               peerUID:(NSString *)peerUID {
    session.qqAvatarPeerUIN = peerUID;
    session.qqAvatarProviderKnown = NO;
    session.notificationIdentityCandidates = @[peerUID];
    if (session.nickname.length == 0) {
        session.nickname = @"我的电脑";
    }
    if (!session.avatarIsPlaceholder && session.avatarData.length > 0) {
        return;
    }
    NSData *avatarData = MFQQDataLineAvatarData();
    if (avatarData.length > 0) {
        session.avatarData = avatarData;
        session.avatarIsPlaceholder = NO;
    }
}

- (BOOL)refreshQQLiveDisplayInventoryFromController:
        (UIViewController *)controller {
    if (![controller isKindOfClass:
            NSClassFromString(MFObservedQQRecentControllerClass)]) {
        NSLog(@"[MeiFlow] qq-live-display event=inventory-unavailable stage=controller controllerPresent=%d controllerClass=%@ identityLogged=0", controller != nil, controller == nil ? @"" : NSStringFromClass(object_getClass(controller)));
        [self.runtime invalidateQQLiveDisplayInventory];
        return NO;
    }
    MFQQDisplayCapabilityRegistry *capabilities = self.qqDisplayCapabilities;
    BOOL frozenReady = capabilities.inventoryReady &&
        capabilities.identityReady &&
        (capabilities.localAvatarReady || capabilities.nativeAvatarReady);
    if (!frozenReady) {
        capabilities = [MFQQDisplayCapabilityRegistry resolveCurrentRuntime];
        self.qqDisplayCapabilities = capabilities;
    }
    BOOL providerReady = capabilities.inventoryReady &&
        capabilities.identityReady &&
        (capabilities.localAvatarReady || capabilities.nativeAvatarReady);
    if (providerReady && !self.qqDisplayCapabilitySummaryLogged) {
        self.qqDisplayCapabilitySummaryLogged = YES;
        NSLog(@"[MeiFlow] qq-live-capability event=resolved inventory=%d identity=%d nickname=%d localAvatar=%d nativeAvatar=%d unread=%d listEvents=%d offsetDiagnosticOnly=1 versionRead=0 identityLogged=0 nicknameLogged=0",
              capabilities.inventoryReady, capabilities.identityReady,
              capabilities.nicknameReady,
              capabilities.localAvatarReady,
              capabilities.nativeAvatarReady,
              capabilities.unreadReady, capabilities.listEventsReady);
    }
    if (!providerReady) {
        NSLog(@"[MeiFlow] qq-live-display event=inventory-unavailable stage=capability inventory=%d identity=%d localAvatar=%d nativeAvatar=%d identityLogged=0", capabilities.inventoryReady, capabilities.identityReady, capabilities.localAvatarReady, capabilities.nativeAvatarReady);
        [self.runtime invalidateQQLiveDisplayInventory];
        return NO;
    }

    Class controllerClass = NSClassFromString(
        MFObservedQQRecentControllerClass);
    SEL partSelector = NSSelectorFromString(@"msgListViewPart");
    id part = MFQQDisplayInvokeObjectGetter(
        controller, controllerClass, partSelector,
        [capabilities implementationForCapability:
            MFQQDisplayCapabilityListPart]);
    Class partClass = NSClassFromString(MFObservedQQListPartClass);
    SEL rawSelector = NSSelectorFromString(@"sessionRawData");
    NSArray *contacts = MFQQDisplayInvokeObjectGetter(
        part, partClass, rawSelector,
        [capabilities implementationForCapability:
            MFQQDisplayCapabilitySessionRawData]);
    if (![contacts isKindOfClass:NSArray.class] || contacts.count == 0 ||
        contacts.count > MFQuickReplySessionCountSafetyLimit) {
        NSLog(@"[MeiFlow] qq-live-display event=inventory-unavailable stage=raw-inventory partPresent=%d partClass=%@ partExpected=%d rawArray=%d rawCount=%lu partDispatchMatches=%d rawDispatchMatches=%d identityLogged=0", part != nil, part == nil ? @"" : NSStringFromClass(object_getClass(part)), partClass != Nil && [part isKindOfClass:partClass], [contacts isKindOfClass:NSArray.class], (unsigned long)([contacts isKindOfClass:NSArray.class] ? contacts.count : 0), MFQQDisplayDispatchMatches(controller, partSelector, [capabilities implementationForCapability:MFQQDisplayCapabilityListPart]), MFQQDisplayDispatchMatches(part, rawSelector, [capabilities implementationForCapability:MFQQDisplayCapabilitySessionRawData]));
        [self.runtime invalidateQQLiveDisplayInventory];
        return NO;
    }

    Class contactClass = NSClassFromString(MFObservedQQCurrentContactClass);
    SEL peerUIDSelector = NSSelectorFromString(@"peerUid");
    SEL peerUINSelector = NSSelectorFromString(@"peerUin");
    SEL chatTypeSelector = NSSelectorFromString(@"chatType");
    SEL peerNameSelector = NSSelectorFromString(@"peerName");
    IMP peerUIDImplementation = [capabilities implementationForCapability:
        MFQQDisplayCapabilityPeerUID];
    IMP peerUINImplementation = [capabilities implementationForCapability:
        MFQQDisplayCapabilityPeerUINSigned];
    IMP chatTypeImplementation = [capabilities implementationForCapability:
        MFQQDisplayCapabilityChatTypeSigned];
    IMP peerNameImplementation = [capabilities implementationForCapability:
        MFQQDisplayCapabilityPeerName];

    NSMutableArray<NSDictionary<NSString *, id> *> *rows =
        [NSMutableArray arrayWithCapacity:contacts.count];
    NSMutableDictionary<MFQQLiveDisplayNativeKey *, NSNumber *> *counts =
        [NSMutableDictionary dictionary];
    NSUInteger invalidCount = 0;
    NSUInteger specialCount = 0;
    int32_t firstInvalidChatType = -1;
    NSUInteger firstInvalidUIDLength = 0;
    BOOL firstInvalidPeerKnown = NO, firstInvalidTypeKnown = NO;
    BOOL firstInvalidPositiveUIN = NO;
    for (id contact in contacts) {
        NSString *peerUID = MFQQDisplayInvokeObjectGetter(
            contact, contactClass, peerUIDSelector, peerUIDImplementation);
        int64_t peerUIN = 0;
        int32_t chatType = -1;
        BOOL peerKnown = MFQQDisplayInvokeInt64(
            contact, contactClass, peerUINSelector, peerUINImplementation,
            &peerUIN);
        BOOL typeKnown = MFQQDisplayInvokeInt32(
            contact, contactClass, chatTypeSelector, chatTypeImplementation,
            &chatType);
        // Of the rows that are neither one-to-one nor group chats only "My
        // Computer" is carried: it is the one with a verified way to open it.
        if (typeKnown && !MFQQDockChatTypeIsSupported(chatType)) {
            specialCount += 1;
            continue;
        }
        MFQQLiveDisplayNativeKey *key = peerKnown && typeKnown ?
            [[MFQQLiveDisplayNativeKey alloc]
                initWithChatType:chatType
                           peerUID:peerUID
                           peerUIN:peerUIN] : nil;
        if (key == nil && typeKnown && chatType == MFQQDataLineChatType) {
            // Left out like the other special rows: one row QQ shapes
            // differently must not make the whole list unavailable.
            specialCount += 1;
            continue;
        }
        if (key == nil) {
            if (invalidCount == 0) {
                firstInvalidChatType = chatType;
                firstInvalidUIDLength = [peerUID isKindOfClass:NSString.class] ? peerUID.length : 0;
                firstInvalidPeerKnown = peerKnown;
                firstInvalidTypeKnown = typeKnown;
                firstInvalidPositiveUIN = peerUIN > 0;
            }
            invalidCount += 1;
            continue;
        }
        counts[key] = @(counts[key].unsignedIntegerValue + 1);
        [rows addObject:@{@"key": key, @"contact": contact}];
    }

    // Validate the entire identity projection before replacing any registry
    // or session state. Known non-chat rows are a complete structural filter;
    // malformed/duplicate identities and unready key material are unavailable.
    NSMutableArray *currentNativeKeys = [NSMutableArray arrayWithCapacity:rows.count];
    NSMutableDictionary *pseudonymsByNativeKey = [NSMutableDictionary dictionary];
    BOOL projectionComplete = invalidCount == 0 &&
        rows.count + specialCount == contacts.count;
    BOOL duplicateRejected = NO, pseudonymRejected = NO;
    for (NSDictionary *row in rows) {
        MFQQLiveDisplayNativeKey *key = row[@"key"];
        NSData *pseudonym = MFQQStableSessionPseudonym(
            self.qqPseudonymKeyMaterial.key, key.chatType, key.peerUID, key.peerUIN);
        if (counts[key].unsignedIntegerValue != 1 || pseudonym.length != 32) {
            duplicateRejected = counts[key].unsignedIntegerValue != 1;
            pseudonymRejected = pseudonym.length != 32;
            projectionComplete = NO;
            break;
        }
        [currentNativeKeys addObject:key];
        pseudonymsByNativeKey[key] = pseudonym;
    }
    if (!projectionComplete ||
        ![self.qqLiveClientRegistry replaceCurrentNativeSessionKeys:currentNativeKeys]) {
        NSLog(@"[MeiFlow] qq-live-display event=inventory-unavailable stage=identity-projection rawCount=%lu normal=%lu special=%lu invalid=%lu firstInvalidChatType=%d firstInvalidUIDLength=%lu peerGetter=%d typeGetter=%d positiveUIN=%d duplicateRejected=%d pseudonymRejected=%d keyReady=%d projectionComplete=%d registryPresent=%d identityLogged=0", (unsigned long)contacts.count, (unsigned long)rows.count, (unsigned long)specialCount, (unsigned long)invalidCount, firstInvalidChatType, (unsigned long)firstInvalidUIDLength, firstInvalidPeerKnown, firstInvalidTypeKnown, firstInvalidPositiveUIN, duplicateRejected, pseudonymRejected, self.qqPseudonymKeyMaterial.key.length == 32, projectionComplete, self.qqLiveClientRegistry != nil);
        [self.runtime invalidateQQLiveDisplayInventory];
        return NO;
    }
    self.qqDisplayInventoryRevision += 1;
    uint64_t inventoryRevision = self.qqDisplayInventoryRevision;
    self.qqLiveInventoryAvailable = YES;
    [self.runtime.sessionsByHandle removeAllObjects];

    NSMutableSet<NSString *> *currentRecordIDs = [NSMutableSet set];
    NSUInteger nativeIndex = 0;
    NSUInteger duplicateCount = 0;
    NSUInteger pseudonymUnavailableCount = 0;
    NSUInteger realAvatarReady = 0;
    NSUInteger unreadKnownCount = 0;
    IMP avatarPathImplementation =
        [capabilities implementationForCapability:
            MFQQDisplayCapabilityAvatarPath];
    IMP unreadImplementation =
        [capabilities implementationForCapability:
            MFQQDisplayCapabilityUnreadCount];
    IMP memoryImplementation =
        [capabilities implementationForCapability:
            MFQQDisplayCapabilityAvatarMemory];
    IMP providerPathImplementation =
        [capabilities implementationForCapability:
            MFQQDisplayCapabilityAvatarPathProvider];
    Class avatarServiceClass = NSClassFromString(
        MFObservedQQProAvatarServiceClass);
    for (NSDictionary<NSString *, id> *row in rows) {
        MFQQLiveDisplayNativeKey *key = row[@"key"];
        id contact = row[@"contact"];
        if (counts[key].unsignedIntegerValue != 1) {
            duplicateCount += 1;
            continue;
        }
        NSData *stablePseudonym = pseudonymsByNativeKey[key];
        if (stablePseudonym.length != 32) {
            pseudonymUnavailableCount += 1;
            continue;
        }
        NSString *clientRecordID = [self.qqLiveClientRegistry
            clientRecordIDForNativeSessionKey:key createIfMissing:NO];
        if (clientRecordID.length == 0) {
            continue;
        }
        [currentRecordIDs addObject:clientRecordID];
        MFPlatformQuickReplySession *session =
            self.runtime.sessionsByIdentity[clientRecordID];
        if (session == nil) {
            session = [MFPlatformQuickReplySession new];
            session.identity = clientRecordID;
            session.clientRecordID = clientRecordID;
            session.nickname = @"";
            session.avatarIsPlaceholder = YES;
            self.runtime.sessionsByIdentity[clientRecordID] = session;
        }
        id nickname = MFQQDisplayInvokeObjectGetter(
            contact, contactClass, peerNameSelector, peerNameImplementation);
        session.nickname = MFQuickReplyNormalizedNickname(nickname);
        session.nativeAnchor = contact;
        session.connectorAnchor = part;
        session.listController = controller;
        session.listIndexPath = nil;
        session.nativeOrder = nativeIndex++;
        session.nativeOrderKnown = YES;
        session.qqDisplayInventoryRevision = inventoryRevision;
        session.qqAvatarProviderIdentity = [NSString stringWithFormat:@"%lld",
            (long long)key.peerUIN];
        session.qqAvatarPeerUIN = session.qqAvatarProviderIdentity;
        NSMutableArray<NSString *> *identityCandidates =
            [NSMutableArray arrayWithObject:key.peerUID];
        if (session.qqAvatarPeerUIN.length > 0 &&
            ![session.qqAvatarPeerUIN isEqualToString:key.peerUID]) {
            [identityCandidates addObject:session.qqAvatarPeerUIN];
        }
        NSData *notificationPseudonym =
            MFQQNotificationPeerUINPseudonym(
                self.qqPseudonymKeyMaterial.key,
                (uint64_t)key.peerUIN);
        NSString *notificationPseudonymCandidate =
            MFNotificationPseudonymCandidateString(
                MFQuickReplyPlatformQQ,
                self.qqPseudonymKeyMaterial.keyID,
                notificationPseudonym);
        if (notificationPseudonymCandidate.length > 0) {
            [identityCandidates addObject:notificationPseudonymCandidate];
        }
        session.notificationIdentityCandidates = [identityCandidates copy];
        session.qqAvatarChatType = key.chatType;
        session.qqAvatarBindingKnown = YES;
        session.stableSessionPseudonym = stablePseudonym;
        session.qqAvatarProviderType = key.chatType == 1 ? 1 : 4;
        session.qqAvatarProviderSize = 140;
        session.qqAvatarProviderShape = 0;
        session.qqAvatarProviderKnown = YES;
        BOOL dataLine = key.chatType == MFQQDataLineChatType;
        if (dataLine) {
            [self applyQQDataLineValuesToSession:session peerUID:key.peerUID];
        }

        NSData *avatarData = nil;
        id localPath = dataLine ? nil : MFQQDisplayInvokeObjectGetter(
            contact, contactClass, NSSelectorFromString(@"avatarPath"),
            avatarPathImplementation);
        avatarData = MFQuickReplyAvatarDataFromLocalPath(localPath);
        if (!dataLine && avatarData.length == 0 &&
            memoryImplementation != NULL) {
            id image = MFQQDisplayInvokeAvatarValue(
                avatarServiceClass,
                NSSelectorFromString(
                    @"loadAvatarImageInMemoryWithIdentity:type:size:shape:"),
                memoryImplementation, session.qqAvatarProviderIdentity,
                session.qqAvatarProviderType, session.qqAvatarProviderSize,
                session.qqAvatarProviderShape);
            if ([image isKindOfClass:UIImage.class]) {
                avatarData = MFQuickReplyNormalizedAvatarData(image);
            }
        }
        if (!dataLine && avatarData.length == 0 &&
            providerPathImplementation != NULL) {
            id providerPath = MFQQDisplayInvokeAvatarValue(
                avatarServiceClass,
                NSSelectorFromString(
                    @"getAvatarPathWithIdentity:type:size:shape:"),
                providerPathImplementation, session.qqAvatarProviderIdentity,
                session.qqAvatarProviderType, session.qqAvatarProviderSize,
                session.qqAvatarProviderShape);
            avatarData = MFQuickReplyAvatarDataFromLocalPath(providerPath);
        }
        if (avatarData.length > 0 &&
            avatarData.length <= MFQuickReplyAvatarByteLimit) {
            session.avatarData = avatarData;
            session.avatarIsPlaceholder = NO;
        }
        realAvatarReady += !session.avatarIsPlaceholder &&
            session.avatarData.length > 0;

        int64_t unread = 0;
        BOOL unreadKnown = MFQQDisplayInvokeInt64(
            contact, contactClass, NSSelectorFromString(@"unreadCnt"),
            unreadImplementation, &unread);
        session.unreadStateKnown = unreadKnown;
        session.hasUnread = unreadKnown && unread > 0;
        unreadKnownCount += unreadKnown;
    }

    for (NSString *recordID in self.runtime.sessionsByIdentity.allKeys.copy) {
        if (![currentRecordIDs containsObject:recordID]) {
            MFPlatformQuickReplySession *removed =
                self.runtime.sessionsByIdentity[recordID];
            if (removed.opaqueHandle.length > 0) {
                [self.runtime.sessionsByHandle removeObjectForKey:
                    removed.opaqueHandle];
            }
            [self.runtime.sessionsByIdentity removeObjectForKey:recordID];
        }
    }
    self.runtime.latestQQRecentController = controller;
    MFVerboseLog(@"[MeiFlow] qq-live-display event=qq-live-inventory input=%lu normal=%lu unique=%lu invalid=%lu special=%lu duplicate=%lu pseudonymUnavailable=%lu pseudonymReady=%d realAvatarReady=%lu unreadKnown=%lu revision=%llu rowTopologyRead=0 indexMapRead=0 activationRequired=0 keyValueLogged=0 keyIDLogged=0 stablePseudonymLogged=0 identityLogged=0 pathLogged=0 avatarBytesLogged=0",
          (unsigned long)contacts.count, (unsigned long)rows.count,
          (unsigned long)currentRecordIDs.count,
          (unsigned long)invalidCount, (unsigned long)specialCount,
          (unsigned long)duplicateCount,
          (unsigned long)pseudonymUnavailableCount,
          self.qqPseudonymKeyMaterial.key.length == 32,
          (unsigned long)realAvatarReady,
          (unsigned long)unreadKnownCount,
          (unsigned long long)inventoryRevision);
    [self.runtime publishQQLiveDisplaySessions];
    [self scheduleQQProductionAvatarLoadsIfPossible];
    return YES;
}

- (void)refreshQQInventoryFromController:(UIViewController *)controller
                                 attempt:(NSUInteger)attempt {
    if (controller == nil || controller != self.runtime.latestQQRecentController ||
        controller.viewIfLoaded.window == nil) {
        return;
    }
    BOOL ready = [self refreshQQLiveDisplayInventoryFromController:controller];
    if (ready) {
        return;
    }
    if (attempt >= 3) {
        return;
    }
    __weak typeof(self) weakSelf = self;
    __weak UIViewController *weakController = controller;
    NSTimeInterval delay = 0.25 * (attempt + 1);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf refreshQQInventoryFromController:weakController
                                           attempt:attempt + 1];
    });
}

- (void)observeQQCollectionSelection:
        (UICollectionView *)collectionView
                                  indexPath:(NSIndexPath *)indexPath {
    if (![collectionView isKindOfClass:UICollectionView.class] ||
        ![indexPath isKindOfClass:NSIndexPath.class]) {
        return;
    }
    UICollectionViewCell *cell =
        [collectionView cellForItemAtIndexPath:indexPath];
    self.runtime.pendingAvatarData = MFObservedAvatarDataFromView(cell, @"qq");
    self.runtime.pendingQQContact = nil;
    UIViewController *controller = self.runtime.latestQQRecentController;
    id part = nil;
    NSArray *contacts = nil;
    NSDictionary *indexMap = nil;
    UICollectionView *currentCollection = nil;
    if ([self qqListContextFromController:controller
                                     part:&part
                                 contacts:&contacts
                                 indexMap:&indexMap
                               collection:&currentCollection] &&
        currentCollection == collectionView) {
        for (id contact in contacts) {
            NSIndexPath *candidate = [self qqIndexPathForContact:contact
                                                        contacts:contacts
                                                        indexMap:indexMap
                                                      collection:collectionView
                                                    mapValueKind:NULL];
            if (![candidate isEqual:indexPath]) {
                continue;
            }
            if (self.runtime.pendingQQContact != nil) {
                self.runtime.pendingQQContact = nil;
                break;
            }
            self.runtime.pendingQQContact = contact;
        }
    }
    MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-list-selection-observed section=%ld row=%ld cellClass=%@ avatarDataPresent=%d contactResolved=%d observerOnly=1 navigationMutated=0 identityLogged=0 avatarBytesLogged=0",
          (long)indexPath.section,
          (long)indexPath.item,
          cell == nil ? @"" : NSStringFromClass(cell.class),
          self.runtime.pendingAvatarData.length > 0,
          self.runtime.pendingQQContact != nil);
}

- (BOOL)observeQQAvatarListBindForView:(id)view
                                peerUIN:(id)peerUIN
                               chatType:(int)chatType {
    NSString *peerValue = MFQuickReplyStringFromValue(peerUIN);
    NSUInteger contactMatchCount = 0;
    NSDictionary<NSString *, id> *identitySources =
        MFObservedQQAvatarIdentitySourcesForBinding(
            self.runtime.latestQQRecentController, peerValue, chatType,
            &contactMatchCount);
    NSMutableDictionary<NSString *, id> *context = [@{
        @"peerValue": peerValue ?: NSNull.null,
        @"chatType": @(chatType),
        @"contactMatchCount": @(contactMatchCount)
    } mutableCopy];
    if (identitySources != nil) {
        [context addEntriesFromDictionary:identitySources];
    }
    [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
        setAssociationValue:[context copy]
        forView:view
        kind:MFPlatformQuickReplyHookAssociationKindQQAvatarBindingContext];
    NSString *peerClass = peerUIN == nil ? @"" :
        NSStringFromClass([peerUIN class]);
    NSString *signature = [NSString stringWithFormat:
        @"%d|%@|%lu|%lu|%d", chatType, peerClass,
        (unsigned long)peerValue.length,
        (unsigned long)contactMatchCount,
        identitySources != nil];
    if ([self.qqAvatarDiagnosticBindSignatures containsObject:signature] ||
        self.qqAvatarDiagnosticBindCount >=
            MFObservedQQAvatarDiagnosticMaximumEvents) {
        return NO;
    }
    [self.qqAvatarDiagnosticBindSignatures addObject:signature];
    self.qqAvatarDiagnosticBindCount += 1;
    UIImage *shownImage = MFObservedQQShownImageForView(view);
    MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-avatar-native-bind uniqueSequence=%lu chatType=%d peerPresent=%d peerClass=%@ peerLength=%lu contactMatchCount=%lu contactResolved=%d shownImageBefore=%d deduplicatedBySignature=1 observerOnly=1 forceDownloadInvoked=0 identityLogged=0 avatarBytesLogged=0",
          (unsigned long)self.qqAvatarDiagnosticBindCount,
          chatType,
          peerValue.length > 0,
          peerClass,
          (unsigned long)peerValue.length,
          (unsigned long)contactMatchCount,
          identitySources != nil,
          shownImage.CGImage != NULL);
    return YES;
}

- (BOOL)observeQQAvatarLoadForView:(id)view
                           identity:(id)identity
                               type:(int64_t)type
                            sceneID:(int64_t)sceneID
                               size:(int64_t)size
                              shape:(int64_t)shape
                          parameter:(id)parameter {
    NSDictionary *context =
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            associationValueForView:view
            kind:MFPlatformQuickReplyHookAssociationKindQQAvatarBindingContext];
    NSString *boundPeer = [context[@"peerValue"]
        isKindOfClass:NSString.class] ? context[@"peerValue"] : nil;
    NSString *identityValue = MFQuickReplyStringFromValue(identity);
    NSNumber *chatType = [context[@"chatType"]
        isKindOfClass:NSNumber.class] ? context[@"chatType"] : nil;
    BOOL identityMatchesBoundPeer = identityValue.length > 0 &&
        boundPeer.length > 0 && [identityValue isEqualToString:boundPeer];
    NSString *peerUID = [context[@"peerUID"]
        isKindOfClass:NSString.class] ? context[@"peerUID"] : nil;
    NSString *peerUIN = [context[@"peerUIN"]
        isKindOfClass:NSString.class] ? context[@"peerUIN"] : nil;
    NSString *nativeID = [context[@"nativeID"]
        isKindOfClass:NSString.class] ? context[@"nativeID"] : nil;
    NSString *contactID = [context[@"contactID"]
        isKindOfClass:NSString.class] ? context[@"contactID"] : nil;
    NSString *diffIdentifier = [context[@"diffIdentifier"]
        isKindOfClass:NSString.class] ? context[@"diffIdentifier"] : nil;
    BOOL matchesPeerUID = identityValue.length > 0 &&
        [identityValue isEqualToString:peerUID];
    BOOL matchesPeerUIN = identityValue.length > 0 &&
        [identityValue isEqualToString:peerUIN];
    BOOL matchesNativeID = identityValue.length > 0 &&
        [identityValue isEqualToString:nativeID];
    BOOL matchesContactID = identityValue.length > 0 &&
        [identityValue isEqualToString:contactID];
    BOOL matchesDiffIdentifier = identityValue.length > 0 &&
        [identityValue isEqualToString:diffIdentifier];
    BOOL providerObserved = NO;
    if (chatType.intValue == 1) {
        providerObserved = identityMatchesBoundPeer && type == 1 &&
            sceneID == 100 && size == 140 && shape == 0;
    } else if (chatType.intValue == 2) {
        providerObserved = identityMatchesBoundPeer && type == 4 &&
            sceneID == 100 && size == 140 && shape == 0;
    } else if (chatType.intValue == 8) {
        providerObserved = identityValue.length > 0 && type == 7 &&
            sceneID == 100 && size == 140 && shape == 1;
    }
    if (providerObserved && boundPeer.length > 0) {
        NSString *bindingKey = [NSString stringWithFormat:@"%d|%@",
            chatType.intValue, boundPeer];
        self.qqObservedAvatarProvidersByBinding[bindingKey] = @{
            @"identity": identityValue,
            @"type": @(type),
            @"size": @(size),
            @"shape": @(shape)
        };
        for (MFPlatformQuickReplySession *session in
                self.runtime.sessionsByIdentity.allValues) {
            if (!session.qqAvatarBindingKnown ||
                session.qqAvatarChatType != chatType.intValue ||
                ![session.qqAvatarPeerUIN isEqualToString:boundPeer]) {
                continue;
            }
            session.qqAvatarProviderIdentity = identityValue;
            session.qqAvatarProviderType = type;
            session.qqAvatarProviderSize = size;
            session.qqAvatarProviderShape = shape;
            session.qqAvatarProviderKnown = YES;
            if (session.opaqueHandle.length > 0 &&
                session.avatarIsPlaceholder) {
                session.avatarURLsExhausted = NO;
                [self.runtime enqueueAvatarLoadForSession:session];
            }
        }
    }
    NSString *identityClass = identity == nil ? @"" :
        NSStringFromClass([identity class]);
    NSString *parameterClass = parameter == nil ? @"" :
        NSStringFromClass([parameter class]);
    NSString *signature = [NSString stringWithFormat:
        @"%d|%d|%d|%@|%lu|%d|%d|%d|%d|%d|%d|%lld|%lld|%lld|%lld|%@",
        context != nil, chatType != nil, chatType.intValue, identityClass,
        (unsigned long)identityValue.length, identityMatchesBoundPeer,
        matchesPeerUID, matchesPeerUIN, matchesNativeID, matchesContactID,
        matchesDiffIdentifier, (long long)type, (long long)sceneID,
        (long long)size, (long long)shape, parameterClass];
    if ([self.qqAvatarDiagnosticLoadSignatures containsObject:signature] ||
        self.qqAvatarDiagnosticLoadCount >=
            MFObservedQQAvatarDiagnosticMaximumEvents) {
        return NO;
    }
    [self.qqAvatarDiagnosticLoadSignatures addObject:signature];
    self.qqAvatarDiagnosticLoadCount += 1;
    UIImage *shownImage = MFObservedQQShownImageForView(view);
    MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-avatar-native-load uniqueSequence=%lu bindingPresent=%d chatTypeKnown=%d chatType=%d identityPresent=%d identityClass=%@ identityLength=%lu identityMatchesBoundPeer=%d matchesPeerUID=%d matchesPeerUIN=%d matchesNativeID=%d matchesContactID=%d matchesDiffIdentifier=%d type=%lld sceneID=%lld size=%lld shape=%lld parameterPresent=%d parameterClass=%@ shownImageBefore=%d deduplicatedBySignature=1 observerOnly=1 forceDownloadInvoked=0 identityLogged=0 avatarBytesLogged=0",
          (unsigned long)self.qqAvatarDiagnosticLoadCount,
          context != nil,
          chatType != nil,
          chatType.intValue,
          identityValue.length > 0,
          identityClass,
          (unsigned long)identityValue.length,
          identityMatchesBoundPeer,
          matchesPeerUID,
          matchesPeerUIN,
          matchesNativeID,
          matchesContactID,
          matchesDiffIdentifier,
          (long long)type,
          (long long)sceneID,
          (long long)size,
          (long long)shape,
          parameter != nil,
          parameterClass,
          shownImage.CGImage != NULL);
    return YES;
}
