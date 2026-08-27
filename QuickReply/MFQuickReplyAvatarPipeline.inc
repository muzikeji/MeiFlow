- (MFPlatformQuickReplySession *)upsertIdentity:(NSString *)identity
                                     nickname:(NSString *)nickname
                                   avatarData:(NSData *)avatarData
                                   realAvatar:(BOOL)realAvatar {
    if (identity.length == 0) {
        return nil;
    }
    MFPlatformQuickReplySession *session =
        self.sessionsByIdentity[identity];
    if (session == nil) {
        if (self.sessionsByIdentity.count >= MFObservedMaximumSessions) {
            return nil;
        }
        session = [MFPlatformQuickReplySession new];
        session.identity = identity;
        session.clientRecordID = NSUUID.UUID.UUIDString;
        session.activationCount = 0;
        self.sessionsByIdentity[identity] = session;
    }
    NSString *normalizedNickname = MFObservedNormalizedNickname(nickname);
    if (normalizedNickname.length > 0) {
        session.nickname = normalizedNickname;
    } else if (session.nickname == nil) {
        session.nickname = @"";
    }
    if (avatarData.length > 0 &&
        avatarData.length <= MFQuickReplyAvatarByteLimit) {
        if (realAvatar || session.avatarData == nil) {
            session.avatarData = avatarData;
            session.avatarIsPlaceholder = !realAvatar;
        }
    } else if (session.avatarData == nil) {
        session.avatarData = MFObservedPlaceholderAvatarData(
            self.platformIdentifier);
        session.avatarIsPlaceholder = YES;
    }
    return session;
}

- (void)scheduleAvatarLoadForSession:(MFPlatformQuickReplySession *)session
                          URLStrings:(NSArray<NSString *> *)URLStrings {
    if (session == nil || !session.avatarIsPlaceholder ||
        self.sessionsByIdentity[session.identity] != session) {
        return;
    }
    NSMutableArray<NSString *> *validated = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (id candidate in URLStrings) {
        NSString *URLString = MFObservedHTTPSURLString(candidate);
        if (URLString.length == 0 || [seen containsObject:URLString]) {
            continue;
        }
        [seen addObject:URLString];
        [validated addObject:URLString];
        if (validated.count == MFObservedMaximumAvatarURLCandidates) {
            break;
        }
    }
    if (validated.count == 0) {
        return;
    }
    NSArray<NSString *> *URLs = [validated copy];
    BOOL sameCandidates = [session.avatarURLStrings isEqualToArray:URLs];
    if (sameCandidates &&
        (self.avatarTasks[session.identity] != nil ||
         self.nativeAvatarCaptureViews[session.identity] != nil ||
         [self.queuedAvatarIdentities containsObject:session.identity] ||
         session.avatarCacheReal ||
         session.avatarURLsExhausted)) {
        return;
    }
    if (!sameCandidates) {
        [self.avatarTasks[session.identity] cancel];
        UIView *captureView =
            self.nativeAvatarCaptureViews[session.identity];
        if (captureView != nil) {
            MFObservedCancelDouyinAvatarCaptureView(
                [captureView isKindOfClass:UIImageView.class] ?
                    (UIImageView *)captureView : nil);
            objc_setAssociatedObject(captureView,
                MFObservedAvatarCaptureHandlerKey, nil,
                OBJC_ASSOCIATION_COPY_NONATOMIC);
            [self.nativeAvatarCaptureViews
                removeObjectForKey:session.identity];
            if (self.activeAvatarLoadCount > 0) {
                self.activeAvatarLoadCount -= 1;
            }
        }
        [self.queuedAvatarIdentities removeObject:session.identity];
        NSIndexSet *queuedIndexes = [self.avatarLoadQueue
            indexesOfObjectsPassingTest:^BOOL(
                MFPlatformQuickReplySession *candidate,
                __unused NSUInteger index,
                __unused BOOL *stop) {
                return [candidate.identity isEqualToString:session.identity];
            }];
        [self.avatarLoadQueue removeObjectsAtIndexes:queuedIndexes];
        session.avatarURLStrings = URLs;
        session.avatarURLAttempt = 0;
        session.avatarURLsExhausted = NO;
        session.avatarCacheReal = NO;
    }
    if (session.opaqueHandle.length > 0 && !session.avatarCacheReal) {
        [self enqueueAvatarLoadForSession:session];
    }
}

- (void)enqueueAvatarLoadForSession:(MFPlatformQuickReplySession *)session {
    BOOL qq = [self.platformIdentifier isEqualToString:@"qq"];
    BOOL douyin = [self.platformIdentifier isEqualToString:@"douyin"];
    BOOL douyinNativeURL = douyin &&
        session.avatarURLAttempt < session.avatarURLStrings.count;
    BOOL douyinExactCell = douyin &&
        session.douyinExactCellAvatarRequired &&
        session.listController != nil && session.listIndexPath != nil;
    if (session == nil || !session.avatarIsPlaceholder ||
        session.avatarCacheReal || session.avatarURLsExhausted ||
        (qq && !session.qqAvatarProviderKnown) ||
        (douyin && !douyinNativeURL && !douyinExactCell) ||
        (!qq && !douyin) ||
        self.sessionsByIdentity[session.identity] != session ||
        self.avatarTasks[session.identity] != nil ||
        [self.activeQQAvatarIdentities containsObject:session.identity] ||
        self.nativeAvatarCaptureViews[session.identity] != nil ||
        [self.queuedAvatarIdentities containsObject:session.identity]) {
        return;
    }
    [self.queuedAvatarIdentities addObject:session.identity];
    [self.avatarLoadQueue addObject:session];
    [self drainAvatarLoadQueue];
}

- (void)drainAvatarLoadQueue {
    NSUInteger remainingScans = self.avatarLoadQueue.count;
    while (self.activeAvatarLoadCount <
               MFObservedMaximumConcurrentAvatarLoads &&
           self.avatarLoadQueue.count > 0 && remainingScans > 0) {
        MFPlatformQuickReplySession *session =
            self.avatarLoadQueue.firstObject;
        [self.avatarLoadQueue removeObjectAtIndex:0];
        [self.queuedAvatarIdentities removeObject:session.identity];
        if (self.avatarTasks[session.identity] != nil ||
            [self.activeQQAvatarIdentities
                containsObject:session.identity] ||
            self.nativeAvatarCaptureViews[session.identity] != nil) {
            [self.avatarLoadQueue addObject:session];
            [self.queuedAvatarIdentities addObject:session.identity];
            remainingScans -= 1;
            continue;
        }
        [self startAvatarLoadForSession:session
                               attempt:session.avatarURLAttempt];
        if (session.douyinExactCellAvatarRequired) {
            return;
        }
        remainingScans = self.avatarLoadQueue.count;
    }
}

- (void)startAvatarLoadForSession:(MFPlatformQuickReplySession *)session
                           attempt:(NSUInteger)attempt {
    if (session == nil || !session.avatarIsPlaceholder ||
        self.sessionsByIdentity[session.identity] != session) {
        return;
    }
    if ([self.platformIdentifier isEqualToString:@"qq"]) {
        [self startQQNativeAvatarLoadForSession:session];
        return;
    }
    if ([self.platformIdentifier isEqualToString:@"douyin"]) {
        if (session.douyinExactCellAvatarRequired) {
            [self startDouyinExactCellAvatarLoadForSession:session];
            return;
        }
        if (attempt >= session.avatarURLStrings.count) {
            return;
        }
        [self startDouyinNativeAvatarLoadForSession:session
                                           attempt:attempt];
        return;
    }
    session.avatarURLAttempt = attempt;
    NSString *identity = [session.identity copy];
    NSArray<NSString *> *candidateSnapshot = session.avatarURLStrings;
    NSString *URLString = candidateSnapshot[attempt];
    uint64_t loadGeneration = self.avatarLoadGeneration;
    self.activeAvatarLoadCount += 1;
    __weak typeof(self) weakSelf = self;
    __block NSURLSessionDataTask *task = nil;
    task = [self.avatarSession
        dataTaskWithURL:[NSURL URLWithString:URLString]
        completionHandler:^(NSData *data, NSURLResponse *response,
                            NSError *error) {
            NSHTTPURLResponse *HTTPResponse =
                [response isKindOfClass:NSHTTPURLResponse.class] ?
                    (NSHTTPURLResponse *)response : nil;
            NSString *MIMEType = [HTTPResponse.MIMEType lowercaseString];
            NSString *failureReason = nil;
            if (error != nil) {
                failureReason = error.code == NSURLErrorCancelled ?
                    @"cancelled" : @"transport";
            } else if (HTTPResponse == nil) {
                failureReason = @"response";
            } else if (HTTPResponse.statusCode < 200 ||
                       HTTPResponse.statusCode >= 300) {
                failureReason = @"http-status";
            } else if (MFObservedHTTPSURLString(
                           HTTPResponse.URL.absoluteString).length == 0) {
                failureReason = @"redirect-rejected";
            } else if (![MIMEType hasPrefix:@"image/"]) {
                failureReason = @"mime";
            } else if (data.length == 0) {
                failureReason = @"empty";
            } else if (data.length >
                       MFObservedMaximumAvatarDownloadBytes) {
                failureReason = @"too-large";
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                typeof(self) strongSelf = weakSelf;
                if (strongSelf == nil) {
                    return;
                }
                if (loadGeneration != strongSelf.avatarLoadGeneration) {
                    return;
                }
                if (strongSelf.activeAvatarLoadCount > 0) {
                    strongSelf.activeAvatarLoadCount -= 1;
                }
                if (strongSelf.avatarTasks[identity] == task) {
                    [strongSelf.avatarTasks removeObjectForKey:identity];
                }
                MFPlatformQuickReplySession *current =
                    strongSelf.sessionsByIdentity[identity];
                if (current == nil) {
                    [strongSelf drainAvatarLoadQueue];
                    return;
                }
                if (current.avatarURLAttempt != attempt ||
                    ![current.avatarURLStrings
                        isEqualToArray:candidateSnapshot]) {
                    [strongSelf drainAvatarLoadQueue];
                    return;
                }
                if (!current.avatarIsPlaceholder || current.avatarCacheReal) {
                    [strongSelf drainAvatarLoadQueue];
                    return;
                }
                NSString *resolvedFailureReason = failureReason;
                NSData *normalized = nil;
                if (resolvedFailureReason == nil) {
                    UIImage *image = [UIImage imageWithData:data];
                    normalized = MFObservedNormalizedAvatarData(image);
                    if (normalized.length == 0) {
                        resolvedFailureReason = @"decode";
                    }
                }
                if (resolvedFailureReason == nil) {
                    current.avatarData = normalized;
                    current.avatarIsPlaceholder = NO;
                    current.avatarURLsExhausted = NO;
                    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-updated platform=%@ sessionCount=%lu source=remote attempt=%lu candidateCount=%lu identityLogged=0 URLLogged=0 avatarBytesLogged=0",
                          strongSelf.platformIdentifier,
                          (unsigned long)strongSelf.sessionsByIdentity.count,
                          (unsigned long)(attempt + 1),
                          (unsigned long)candidateSnapshot.count);
                    [strongSelf scheduleAvatarRepublish];
                    [strongSelf drainAvatarLoadQueue];
                    return;
                }
                NSUInteger nextAttempt = attempt + 1;
                BOOL hasFallback = nextAttempt < candidateSnapshot.count &&
                    ![resolvedFailureReason isEqualToString:@"cancelled"];
                NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-load-failed platform=%@ reason=%@ attempt=%lu candidateCount=%lu fallback=%d identityLogged=0 URLLogged=0 avatarBytesLogged=0",
                      strongSelf.platformIdentifier,
                      resolvedFailureReason,
                      (unsigned long)(attempt + 1),
                      (unsigned long)candidateSnapshot.count,
                      hasFallback);
                if (hasFallback) {
                    current.avatarURLAttempt = nextAttempt;
                    [strongSelf enqueueAvatarLoadForSession:current];
                } else {
                    current.avatarURLsExhausted =
                        ![resolvedFailureReason isEqualToString:@"cancelled"];
                }
                [strongSelf drainAvatarLoadQueue];
            });
        }];
    self.avatarTasks[session.identity] = task;
    [task resume];
}

- (void)startQQNativeAvatarLoadForSession:
            (MFPlatformQuickReplySession *)session {
    Class serviceClass = NSClassFromString(
        MFObservedQQProAvatarServiceClass);
    Class metaClass = object_getClass(serviceClass);
    IMP memoryImplementation = NULL;
    IMP loadImplementation = NULL;
    IMP pathImplementation = NULL;
    SEL memorySelector = NSSelectorFromString(
        @"loadAvatarImageInMemoryWithIdentity:type:size:shape:");
    SEL loadSelector = NSSelectorFromString(
        @"loadAvatarImageWithIdentity:type:size:shape:completeBlock:");
    SEL pathSelector = NSSelectorFromString(
        @"getAvatarPathWithIdentity:type:size:shape:");
    BOOL ready = session != nil && session.avatarIsPlaceholder &&
        session.qqAvatarProviderKnown &&
        session.qqAvatarProviderIdentity.length > 0 &&
        self.sessionsByIdentity[session.identity] == session &&
        ![self.activeQQAvatarIdentities containsObject:session.identity] &&
        MFObservedMethodContract(metaClass, memorySelector,
            "@48@0:8@16q24q32q40", @"QQ",
            MFObservedQQProAvatarMemoryOffset, &memoryImplementation) &&
        MFObservedMethodContract(metaClass, loadSelector,
            "@56@0:8@16q24q32q40@?48", @"QQ",
            MFObservedQQProAvatarAsyncLoadOffset, &loadImplementation) &&
        MFObservedMethodContract(metaClass, pathSelector,
            "@48@0:8@16q24q32q40", @"QQ",
            MFObservedQQProAvatarPathOffset, &pathImplementation);
    if (!ready) {
        session.avatarURLsExhausted = YES;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-load-failed platform=qq reason=native-provider-unavailable fallback=0 forceDownloadInvoked=0 identityLogged=0 avatarBytesLogged=0");
        [self drainAvatarLoadQueue];
        return;
    }

    NSString *sessionIdentity = [session.identity copy];
    NSString *providerIdentity = [session.qqAvatarProviderIdentity copy];
    int64_t providerType = session.qqAvatarProviderType;
    int64_t providerSize = session.qqAvatarProviderSize;
    int64_t providerShape = session.qqAvatarProviderShape;
    uint64_t generation = self.avatarLoadGeneration;
    [self.activeQQAvatarIdentities addObject:sessionIdentity];
    self.activeAvatarLoadCount += 1;
    __weak typeof(self) weakSelf = self;
    void (^finish)(UIImage *, NSString *) =
        ^(UIImage *image, NSString *source) {
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            if (strongSelf == nil ||
                generation != strongSelf.avatarLoadGeneration ||
                ![strongSelf.activeQQAvatarIdentities
                    containsObject:sessionIdentity]) {
                return;
            }
            [strongSelf.activeQQAvatarIdentities
                removeObject:sessionIdentity];
            if (strongSelf.activeAvatarLoadCount > 0) {
                strongSelf.activeAvatarLoadCount -= 1;
            }
            MFPlatformQuickReplySession *current =
                strongSelf.sessionsByIdentity[sessionIdentity];
            NSData *avatarData = MFObservedNormalizedAvatarData(image);
            if (current != nil && current.avatarIsPlaceholder &&
                !current.avatarCacheReal && avatarData.length > 0) {
                current.avatarData = avatarData;
                current.avatarIsPlaceholder = NO;
                current.avatarURLsExhausted = NO;
                NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-updated platform=qq sessionCount=%lu source=qq-native-provider stage=%@ forceDownloadInvoked=0 identityLogged=0 avatarBytesLogged=0",
                      (unsigned long)strongSelf.sessionsByIdentity.count,
                      source);
                [strongSelf scheduleAvatarRepublish];
            } else if (current != nil && current.avatarIsPlaceholder) {
                current.avatarURLsExhausted = YES;
                NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-load-failed platform=qq reason=native-provider-%@ fallback=0 forceDownloadInvoked=0 identityLogged=0 avatarBytesLogged=0",
                      source);
            }
            [strongSelf drainAvatarLoadQueue];
        });
    };

    @try {
        id memoryImage = ((id (*)(id, SEL, id, int64_t, int64_t,
            int64_t))(void *)memoryImplementation)(serviceClass,
                memorySelector, providerIdentity, providerType,
                providerSize, providerShape);
        if ([memoryImage isKindOfClass:UIImage.class] &&
            ((UIImage *)memoryImage).CGImage != NULL) {
            finish(memoryImage, @"memory");
            return;
        }
        id path = ((id (*)(id, SEL, id, int64_t, int64_t, int64_t))
            (void *)pathImplementation)(serviceClass, pathSelector,
                providerIdentity, providerType, providerSize,
                providerShape);
        NSData *pathData = MFObservedAvatarDataFromLocalPath(path);
        UIImage *pathImage = pathData.length > 0 ?
            [UIImage imageWithData:pathData] : nil;
        if (pathImage.CGImage != NULL) {
            finish(pathImage, @"path");
            return;
        }
        void (^completion)(UIImage *) = ^(UIImage *image) {
            finish(image, image.CGImage != NULL ? @"completion" : @"empty");
        };
        (void)((id (*)(id, SEL, id, int64_t, int64_t,
            int64_t, id))(void *)loadImplementation)(serviceClass,
                loadSelector, providerIdentity, providerType,
                providerSize, providerShape, completion);
    } @catch (__unused NSException *exception) {
        finish(nil, @"exception");
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFObservedQQNativeAvatarTimeout * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil ||
            generation != strongSelf.avatarLoadGeneration ||
            ![strongSelf.activeQQAvatarIdentities
                containsObject:sessionIdentity]) {
            return;
        }
        finish(nil, @"timeout");
    });
}

- (void)startDouyinExactCellAvatarLoadForSession:
            (MFPlatformQuickReplySession *)session {
    UIViewController *controller = session.listController;
    UITableView *tableView = MFObservedTableViewInView(
        controller.viewIfLoaded);
    NSIndexPath *indexPath = session.listIndexPath;
    BOOL ready = session != nil && session.avatarIsPlaceholder &&
        session.douyinExactCellAvatarRequired && controller != nil &&
        tableView != nil && indexPath != nil && indexPath.section == 0 &&
        indexPath.row >= 0 &&
        indexPath.row < [tableView numberOfRowsInSection:0];
    if (!ready) {
        session.avatarURLsExhausted = YES;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-load-failed platform=douyin reason=exact-cell-unavailable fallback=0 identityLogged=0 avatarBytesLogged=0");
        dispatch_async(dispatch_get_main_queue(), ^{
            [self drainAvatarLoadQueue];
        });
        return;
    }
    self.activeAvatarLoadCount += 1;
    CGPoint originalOffset = tableView.contentOffset;
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    BOOL materialized = cell != nil;
    @try {
        if (!materialized) {
            [UIView performWithoutAnimation:^{
                [tableView scrollToRowAtIndexPath:indexPath
                    atScrollPosition:UITableViewScrollPositionMiddle
                    animated:NO];
                [tableView layoutIfNeeded];
            }];
            cell = [tableView cellForRowAtIndexPath:indexPath];
            materialized = cell != nil;
        }
    } @catch (__unused NSException *exception) {
        cell = nil;
        materialized = NO;
    }
    NSData *avatarData = materialized ?
        MFObservedDouyinAvatarDataFromExactCell(cell) : nil;
    [UIView performWithoutAnimation:^{
        [tableView setContentOffset:originalOffset animated:NO];
        [tableView layoutIfNeeded];
    }];
    if (self.activeAvatarLoadCount > 0) {
        self.activeAvatarLoadCount -= 1;
    }
    MFPlatformQuickReplySession *current =
        self.sessionsByIdentity[session.identity];
    if (current == session && current.avatarIsPlaceholder &&
        avatarData.length > 0) {
        current.avatarData = avatarData;
        current.avatarIsPlaceholder = NO;
        current.avatarURLsExhausted = NO;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-updated platform=douyin sessionCount=%lu source=app-native-exact-cell materialized=%d identityLogged=0 URLLogged=0 avatarBytesLogged=0",
              (unsigned long)self.sessionsByIdentity.count,
              materialized);
        [self scheduleAvatarRepublish];
    } else if (current == session) {
        current.avatarURLsExhausted = YES;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-load-failed platform=douyin reason=exact-cell-image-unavailable fallback=0 materialized=%d identityLogged=0 URLLogged=0 avatarBytesLogged=0",
              materialized);
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [self drainAvatarLoadQueue];
    });
}

- (void)startDouyinNativeAvatarLoadForSession:
            (MFPlatformQuickReplySession *)session
                                         attempt:(NSUInteger)attempt {
    if (session == nil || !session.avatarIsPlaceholder ||
        self.sessionsByIdentity[session.identity] != session ||
        attempt >= session.avatarURLStrings.count ||
        self.nativeAvatarCaptureViews[session.identity] != nil) {
        return;
    }
    Class captureClass = MFObservedDouyinAvatarCaptureViewClass();
    Class utilityClass = NSClassFromString(
        MFObservedDouyinAvatarUtilityClass);
    id utility = MFObservedInvokeClassObjectGetter(
        utilityClass, @"sharedInstance", @"AwemeCore",
        MFObservedDouyinAvatarUtilitySharedOffset);
    Class avatarCacheManagerClass = NSClassFromString(
        MFObservedDouyinAvatarCacheManagerClass);
    UIImage *placeholder = MFObservedInvokeClassObjectGetter(
        avatarCacheManagerClass, @"defaultAvatarPlaceholder", @"AwemeCore",
        MFObservedDouyinAvatarPlaceholderOffset);
    NSData *placeholderData = MFObservedNormalizedAvatarData(placeholder);
    SEL loadSelector = NSSelectorFromString(
        @"loadAvatarWithIMCacheWithImageView:URLArray:placeholder:shareModel:roundCornerRatio:trackScene:completion:");
    IMP loadImplementation = NULL;
    BOOL ready = captureClass != Nil && utility != nil &&
        placeholderData.length > 0 &&
        MFObservedMethodContract(
            utilityClass, loadSelector,
            "v72@0:8@16@24@32@40d48@56@?64", @"AwemeCore",
            MFObservedDouyinAvatarUtilityLoadOffset,
            &loadImplementation);
    NSMutableArray<NSURL *> *URLs = [NSMutableArray array];
    for (NSUInteger index = attempt;
         index < session.avatarURLStrings.count; index += 1) {
        NSURL *URL = [NSURL URLWithString:session.avatarURLStrings[index]];
        if (URL != nil) {
            [URLs addObject:URL];
        }
    }
    if (!ready || URLs.count == 0) {
        session.avatarURLsExhausted = YES;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-load-failed platform=douyin reason=native-loader-unavailable attempt=%lu candidateCount=%lu fallback=0 identityLogged=0 URLLogged=0 avatarBytesLogged=0",
              (unsigned long)(attempt + 1),
              (unsigned long)session.avatarURLStrings.count);
        [self drainAvatarLoadQueue];
        return;
    }
    session.avatarURLAttempt = attempt;
    NSString *identity = [session.identity copy];
    NSArray<NSString *> *candidateSnapshot = session.avatarURLStrings;
    uint64_t loadGeneration = self.avatarLoadGeneration;
    UIImageView *captureView = [[captureClass alloc]
        initWithFrame:CGRectMake(0.0, 0.0, 96.0, 96.0)];
    if (captureView == nil) {
        session.avatarURLsExhausted = YES;
        [self drainAvatarLoadQueue];
        return;
    }
    self.activeAvatarLoadCount += 1;
    self.nativeAvatarCaptureViews[identity] = captureView;
    __weak typeof(self) weakSelf = self;
    __weak UIImageView *weakCaptureView = captureView;
    MFObservedAvatarCaptureHandler handler = ^(UIImage *image) {
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            UIImageView *strongCaptureView = weakCaptureView;
            if (strongSelf == nil || strongCaptureView == nil ||
                loadGeneration != strongSelf.avatarLoadGeneration ||
                strongSelf.nativeAvatarCaptureViews[identity] !=
                    strongCaptureView) {
                return;
            }
            NSData *normalized = MFObservedNormalizedAvatarData(image);
            if (normalized.length == 0 ||
                [normalized isEqualToData:placeholderData]) {
                return;
            }
            MFObservedCancelDouyinAvatarCaptureView(strongCaptureView);
            objc_setAssociatedObject(strongCaptureView,
                MFObservedAvatarCaptureHandlerKey, nil,
                OBJC_ASSOCIATION_COPY_NONATOMIC);
            [strongSelf.nativeAvatarCaptureViews removeObjectForKey:identity];
            if (strongSelf.activeAvatarLoadCount > 0) {
                strongSelf.activeAvatarLoadCount -= 1;
            }
            MFPlatformQuickReplySession *current =
                strongSelf.sessionsByIdentity[identity];
            if (current == nil || current.avatarURLAttempt != attempt ||
                ![current.avatarURLStrings
                    isEqualToArray:candidateSnapshot] ||
                !current.avatarIsPlaceholder || current.avatarCacheReal) {
                [strongSelf drainAvatarLoadQueue];
                return;
            }
            current.avatarData = normalized;
            current.avatarIsPlaceholder = NO;
            current.avatarURLsExhausted = NO;
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-updated platform=douyin sessionCount=%lu source=app-native-loader candidateCount=%lu identityLogged=0 URLLogged=0 avatarBytesLogged=0",
                  (unsigned long)strongSelf.sessionsByIdentity.count,
                  (unsigned long)candidateSnapshot.count);
            [strongSelf scheduleAvatarRepublish];
            [strongSelf drainAvatarLoadQueue];
        });
    };
    objc_setAssociatedObject(captureView,
        MFObservedAvatarCaptureHandlerKey, handler,
        OBJC_ASSOCIATION_COPY_NONATOMIC);
    @try {
        ((void (*)(id, SEL, id, id, id, id, double, id, id))(void *)
            loadImplementation)(
                utility, loadSelector, captureView, [URLs copy],
                placeholder, nil, 0.5, nil, nil);
    } @catch (__unused NSException *exception) {
        MFObservedCancelDouyinAvatarCaptureView(captureView);
        objc_setAssociatedObject(captureView,
            MFObservedAvatarCaptureHandlerKey, nil,
            OBJC_ASSOCIATION_COPY_NONATOMIC);
        [self.nativeAvatarCaptureViews removeObjectForKey:identity];
        if (self.activeAvatarLoadCount > 0) {
            self.activeAvatarLoadCount -= 1;
        }
        session.avatarURLsExhausted = YES;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-load-failed platform=douyin reason=native-loader-exception attempt=%lu candidateCount=%lu fallback=0 identityLogged=0 URLLogged=0 avatarBytesLogged=0",
              (unsigned long)(attempt + 1),
              (unsigned long)candidateSnapshot.count);
        [self drainAvatarLoadQueue];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFObservedDouyinNativeAvatarTimeout * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        UIImageView *strongCaptureView = weakCaptureView;
        if (strongSelf == nil || strongCaptureView == nil ||
            loadGeneration != strongSelf.avatarLoadGeneration ||
            strongSelf.nativeAvatarCaptureViews[identity] !=
                strongCaptureView) {
            return;
        }
        MFObservedCancelDouyinAvatarCaptureView(strongCaptureView);
        objc_setAssociatedObject(strongCaptureView,
            MFObservedAvatarCaptureHandlerKey, nil,
            OBJC_ASSOCIATION_COPY_NONATOMIC);
        [strongSelf.nativeAvatarCaptureViews removeObjectForKey:identity];
        if (strongSelf.activeAvatarLoadCount > 0) {
            strongSelf.activeAvatarLoadCount -= 1;
        }
        MFPlatformQuickReplySession *current =
            strongSelf.sessionsByIdentity[identity];
        if (current != nil && current.avatarURLAttempt == attempt &&
            [current.avatarURLStrings isEqualToArray:candidateSnapshot] &&
            current.avatarIsPlaceholder) {
            current.avatarURLsExhausted = YES;
        }
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-load-failed platform=douyin reason=native-loader-timeout attempt=%lu candidateCount=%lu fallback=0 identityLogged=0 URLLogged=0 avatarBytesLogged=0",
              (unsigned long)(attempt + 1),
              (unsigned long)candidateSnapshot.count);
        [strongSelf drainAvatarLoadQueue];
    });
}

- (void)cancelAvatarLoadsForBackground:(NSNotification *)notification {
    (void)notification;
    self.avatarLoadGeneration += 1;
    for (NSURLSessionDataTask *task in self.avatarTasks.allValues) {
        [task cancel];
    }
    [self.avatarTasks removeAllObjects];
    for (UIView *captureView in
            self.nativeAvatarCaptureViews.allValues) {
        MFObservedCancelDouyinAvatarCaptureView(
            [captureView isKindOfClass:UIImageView.class] ?
                (UIImageView *)captureView : nil);
        objc_setAssociatedObject(captureView,
            MFObservedAvatarCaptureHandlerKey, nil,
            OBJC_ASSOCIATION_COPY_NONATOMIC);
    }
    [self.nativeAvatarCaptureViews removeAllObjects];
    [self.activeQQAvatarIdentities removeAllObjects];
    [self.avatarLoadQueue removeAllObjects];
    [self.queuedAvatarIdentities removeAllObjects];
    self.activeAvatarLoadCount = 0;
    self.avatarRepublishBatchSequence += 1;
    self.avatarRepublishScheduled = NO;
    self.avatarRepublishBatchStartedAt = nil;
    for (MFPlatformQuickReplySession *session in
            self.sessionsByIdentity.allValues) {
        if (session.avatarIsPlaceholder && !session.avatarCacheReal) {
            session.avatarURLsExhausted = NO;
        }
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-loads-cancelled platform=%@ reason=application-background active=0 queued=0 identityLogged=0 URLLogged=0 avatarBytesLogged=0",
          self.platformIdentifier);
}

- (void)scheduleAvatarRepublish {
    NSDate *now = [NSDate date];
    if (!self.avatarRepublishScheduled) {
        self.avatarRepublishScheduled = YES;
        self.avatarRepublishBatchStartedAt = now;
        self.avatarRepublishBatchSequence += 1;
    }
    self.avatarRepublishDirtySequence += 1;
    uint64_t batchSequence = self.avatarRepublishBatchSequence;
    uint64_t dirtySequence = self.avatarRepublishDirtySequence;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFObservedAvatarRepublishDebounce * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil ||
            strongSelf.avatarRepublishBatchSequence != batchSequence ||
            !strongSelf.avatarRepublishScheduled) {
            return;
        }
        NSDate *firedAt = [NSDate date];
        NSTimeInterval elapsed = [firedAt timeIntervalSinceDate:
            strongSelf.avatarRepublishBatchStartedAt ?: firedAt];
        BOOL dirtyChanged = strongSelf.avatarRepublishDirtySequence !=
            dirtySequence;
        if (dirtyChanged && elapsed <
                MFObservedAvatarRepublishMaximumLatency) {
            return;
        }
        strongSelf.avatarRepublishScheduled = NO;
        strongSelf.avatarRepublishBatchStartedAt = nil;
        strongSelf.avatarRepublishBatchSequence += 1;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-batch-publish platform=%@ elapsedMilliseconds=%ld dirtySequence=%llu identityLogged=0 avatarBytesLogged=0",
              strongSelf.platformIdentifier,
              (long)llround(elapsed * 1000.0),
              (unsigned long long)strongSelf.avatarRepublishDirtySequence);
        [strongSelf publishSessions];
    });
}
