- (NSString *)avatarDiagnosticDigest:(NSData *)data {
    if (data.length == 0 || data.length > MFQuickReplyAvatarByteLimit) return @"none";
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *value = [NSMutableString stringWithCapacity:16];
    for (NSUInteger index = 0; index < 8; index++) [value appendFormat:@"%02x", digest[index]];
    return value;
}

- (void)recordDouyinAvatarStateForSession:(MFPlatformQuickReplySession *)session
                                   phase:(NSString *)phase {
    if (session == nil || self.sessionsByIdentity[session.identity] != session) return;
    NSData *modelData = MFObservedDouyinAvatarDataFromModel(session.nativeAnchor);
    id placeholder = MFObservedInvokeClassObjectGetter(
        NSClassFromString(MFObservedDouyinAvatarCacheManagerClass),
        @"defaultAvatarPlaceholder", @"AwemeCore", MFObservedDouyinAvatarPlaceholderOffset);
    NSData *defaultData = MFQuickReplyNormalizedAvatarData(placeholder);
    MFObservedDouyinAvatarSources sources = {0};
    NSArray *currentURLs = MFObservedDouyinAvatarURLsFromModel(session.nativeAnchor, &sources);
    MFVerboseLog(@"[MeiFlow] douyin-avatar-state event=selected phase=%@ nativeOrder=%lu placeholder=%d exhausted=%d urlCount=%lu currentURLCount=%lu exactCellRequired=%d modelClass=%@ modelBytes=%lu defaultBytes=%lu modelMatchesDefault=%d sessionDigest=%@ modelDigest=%@ defaultDigest=%@ queued=%d activeCapture=%d getterOnly=1 identityLogged=0 URLLogged=0 avatarBytesLogged=0",
          phase, (unsigned long)session.nativeOrder, session.avatarIsPlaceholder,
          session.avatarURLsExhausted,
          (unsigned long)session.avatarURLStrings.count, (unsigned long)currentURLs.count,
          session.douyinExactCellAvatarRequired,
          session.nativeAnchor == nil ? @"" : NSStringFromClass(object_getClass(session.nativeAnchor)),
          (unsigned long)modelData.length, (unsigned long)defaultData.length,
          modelData.length > 0 && [modelData isEqualToData:defaultData],
          [self avatarDiagnosticDigest:session.avatarData], [self avatarDiagnosticDigest:modelData],
          [self avatarDiagnosticDigest:defaultData],
          [self.queuedAvatarIdentities containsObject:session.identity],
          self.nativeAvatarCaptureViews[session.identity] != nil);
}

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
        self.sessionsByIdentity[identity] = session;
    }
    NSString *normalizedNickname = MFQuickReplyNormalizedNickname(nickname);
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
        session.avatarData = MFQuickReplyPlaceholderAvatarData(
            self.platformIdentifier);
        session.avatarIsPlaceholder = YES;
    }
    return session;
}

// The image a list of avatar URLs names: the file name of the first one. Host,
// size directory and query differ between CDN mirrors and requests for the
// same picture; the file name changes when the contact changes the avatar.
static NSString *MFQuickReplyAvatarSourceKey(NSArray<NSString *> *URLStrings) {
    NSString *first = [URLStrings.firstObject isKindOfClass:NSString.class] ?
        URLStrings.firstObject : nil;
    NSString *name = first.length == 0 ? nil :
        [NSURLComponents componentsWithString:first].path.lastPathComponent;
    return name.length > 0 && name.length <= 256 ? name : @"";
}

// A session takes a loaded image while it shows the placeholder, or while a
// real avatar is being replaced by a newer one (the old one stays on screen).
static BOOL MFQuickReplySessionAwaitsAvatar(MFPlatformQuickReplySession *session) {
    return session.avatarIsPlaceholder || session.avatarRefreshPending;
}

static void MFQuickReplyAvatarLoadFailed(MFPlatformQuickReplySession *session) {
    session.avatarURLsExhausted = YES;
    if (session.avatarRefreshPending) {
        // Keep the avatar that is shown; do not try this image again.
        session.avatarRefreshPending = NO;
        session.avatarRefreshAttemptedKey =
            MFQuickReplyAvatarSourceKey(session.avatarURLStrings);
    }
}

- (void)scheduleAvatarLoadForSession:(MFPlatformQuickReplySession *)session
                          URLStrings:(NSArray<NSString *> *)URLStrings {
    if (session == nil ||
        self.sessionsByIdentity[session.identity] != session) {
        return;
    }
    NSMutableArray<NSString *> *validated = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (id candidate in URLStrings) {
        NSString *URLString = MFQuickReplyHTTPSURLString(candidate);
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
    if (!session.avatarIsPlaceholder) {
        // A real avatar is shown. The App names another image now (the
        // contact changed the avatar), or the shown one was restored without
        // its source (a cache file written before the source was kept).
        NSString *sourceKey = MFQuickReplyAvatarSourceKey(URLs);
        if (sourceKey.length == 0 ||
            [sourceKey isEqualToString:session.avatarSourceKey] ||
            [sourceKey isEqualToString:session.avatarRefreshAttemptedKey]) {
            return;
        }
        session.avatarRefreshPending = YES;
    }
    BOOL sameCandidates = [session.avatarURLStrings isEqualToArray:URLs];
    if (sameCandidates &&
        (self.avatarTasks[session.identity] != nil ||
         self.nativeAvatarCaptureViews[session.identity] != nil ||
         [self.queuedAvatarIdentities containsObject:session.identity] ||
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
            [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
                clearAssociationForView:captureView
                kind:MFPlatformQuickReplyHookAssociationKindAvatarCaptureHandler];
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
    }
    if (session.opaqueHandle.length > 0) {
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
    if (session == nil || !MFQuickReplySessionAwaitsAvatar(session) ||
        session.avatarURLsExhausted ||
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
    NSUInteger maximumConcurrentAvatarLoads =
        [self.platformIdentifier isEqualToString:@"qq"] ?
            MFQQProductionMaximumConcurrentAvatarLoads :
            MFObservedMaximumConcurrentAvatarLoads;
    while (self.activeAvatarLoadCount <
               maximumConcurrentAvatarLoads &&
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
    if (session == nil || !MFQuickReplySessionAwaitsAvatar(session) ||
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
            } else if (MFQuickReplyHTTPSURLString(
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
                if (!MFQuickReplySessionAwaitsAvatar(current)) {
                    [strongSelf drainAvatarLoadQueue];
                    return;
                }
                NSString *resolvedFailureReason = failureReason;
                NSData *normalized = nil;
                if (resolvedFailureReason == nil) {
                    UIImage *image = [UIImage imageWithData:data];
                    normalized = MFQuickReplyNormalizedAvatarData(image);
                    if (normalized.length == 0) {
                        resolvedFailureReason = @"decode";
                    }
                }
                if (resolvedFailureReason == nil) {
                    current.avatarData = normalized;
                    current.avatarIsPlaceholder = NO;
                    current.avatarRefreshPending = NO;
                    current.avatarSourceKey =
                        MFQuickReplyAvatarSourceKey(candidateSnapshot);
                    current.avatarURLsExhausted = NO;
                    MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-updated platform=%@ sessionCount=%lu source=remote attempt=%lu candidateCount=%lu identityLogged=0 URLLogged=0 avatarBytesLogged=0",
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
                } else if (![resolvedFailureReason isEqualToString:@"cancelled"]) {
                    MFQuickReplyAvatarLoadFailed(current);
                }
                [strongSelf drainAvatarLoadQueue];
            });
        }];
    self.avatarTasks[session.identity] = task;
    [task resume];
}

- (void)startQQNativeAvatarLoadForSession:
            (MFPlatformQuickReplySession *)session {
    [self.qqAdapter startQQProductionAvatarLoadForSession:session];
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
        MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-updated platform=douyin sessionCount=%lu source=app-native-exact-cell materialized=%d identityLogged=0 URLLogged=0 avatarBytesLogged=0",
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
    if (session == nil || !MFQuickReplySessionAwaitsAvatar(session) ||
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
    NSData *placeholderData = MFQuickReplyNormalizedAvatarData(placeholder);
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
        MFQuickReplyAvatarLoadFailed(session);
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
        MFQuickReplyAvatarLoadFailed(session);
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
            NSData *normalized = MFQuickReplyNormalizedAvatarData(image);
            if (normalized.length == 0 ||
                [normalized isEqualToData:placeholderData]) {
                return;
            }
            MFObservedCancelDouyinAvatarCaptureView(strongCaptureView);
            [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
                clearAssociationForView:strongCaptureView
                kind:MFPlatformQuickReplyHookAssociationKindAvatarCaptureHandler];
            [strongSelf.nativeAvatarCaptureViews removeObjectForKey:identity];
            if (strongSelf.activeAvatarLoadCount > 0) {
                strongSelf.activeAvatarLoadCount -= 1;
            }
            MFPlatformQuickReplySession *current =
                strongSelf.sessionsByIdentity[identity];
            if (current != session || current.avatarURLAttempt != attempt ||
                ![current.avatarURLStrings
                    isEqualToArray:candidateSnapshot] ||
                !MFQuickReplySessionAwaitsAvatar(current)) {
                [strongSelf drainAvatarLoadQueue];
                return;
            }
            current.avatarData = normalized;
            current.avatarIsPlaceholder = NO;
            current.avatarRefreshPending = NO;
            current.avatarSourceKey =
                MFQuickReplyAvatarSourceKey(candidateSnapshot);
            current.avatarURLsExhausted = NO;
            MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-updated platform=douyin sessionCount=%lu source=app-native-loader candidateCount=%lu identityLogged=0 URLLogged=0 avatarBytesLogged=0",
                  (unsigned long)strongSelf.sessionsByIdentity.count,
                  (unsigned long)candidateSnapshot.count);
            [strongSelf scheduleAvatarRepublish];
            [strongSelf drainAvatarLoadQueue];
        });
    };
    [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
        setAssociationValue:handler
        forView:captureView
        kind:MFPlatformQuickReplyHookAssociationKindAvatarCaptureHandler];
    @try {
        ((void (*)(id, SEL, id, id, id, id, double, id, id))(void *)
            loadImplementation)(
                utility, loadSelector, captureView, [URLs copy],
                placeholder, nil, 0.5, nil, nil);
    } @catch (__unused NSException *exception) {
        MFObservedCancelDouyinAvatarCaptureView(captureView);
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            clearAssociationForView:captureView
            kind:MFPlatformQuickReplyHookAssociationKindAvatarCaptureHandler];
        [self.nativeAvatarCaptureViews removeObjectForKey:identity];
        if (self.activeAvatarLoadCount > 0) {
            self.activeAvatarLoadCount -= 1;
        }
        MFQuickReplyAvatarLoadFailed(session);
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
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            clearAssociationForView:strongCaptureView
            kind:MFPlatformQuickReplyHookAssociationKindAvatarCaptureHandler];
        [strongSelf.nativeAvatarCaptureViews removeObjectForKey:identity];
        if (strongSelf.activeAvatarLoadCount > 0) {
            strongSelf.activeAvatarLoadCount -= 1;
        }
        MFPlatformQuickReplySession *current =
            strongSelf.sessionsByIdentity[identity];
        if (current == session && current.avatarURLAttempt == attempt &&
            [current.avatarURLStrings isEqualToArray:candidateSnapshot] &&
            MFQuickReplySessionAwaitsAvatar(current)) {
            MFQuickReplyAvatarLoadFailed(current);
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
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            clearAssociationForView:captureView
            kind:MFPlatformQuickReplyHookAssociationKindAvatarCaptureHandler];
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            clearAssociationForView:captureView
            kind:MFPlatformQuickReplyHookAssociationKindQQAvatarProductionLoad];
    }
    [self.nativeAvatarCaptureViews removeAllObjects];
    [self.qqAdapter.qqAvatarLoadTasksByIdentity removeAllObjects];
    [self.activeQQAvatarIdentities removeAllObjects];
    [self.avatarLoadQueue removeAllObjects];
    [self.queuedAvatarIdentities removeAllObjects];
    self.activeAvatarLoadCount = 0;
    self.avatarRepublishBatchSequence += 1;
    self.avatarRepublishScheduled = NO;
    self.avatarRepublishBatchStartedAt = nil;
    for (MFPlatformQuickReplySession *session in
            self.sessionsByIdentity.allValues) {
        if (session.avatarIsPlaceholder) {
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
        MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-batch-publish platform=%@ elapsedMilliseconds=%ld dirtySequence=%llu identityLogged=0 avatarBytesLogged=0",
              strongSelf.platformIdentifier,
              (long)llround(elapsed * 1000.0),
              (unsigned long long)strongSelf.avatarRepublishDirtySequence);
        [strongSelf publishSessions];
    });
}
