#import "MFSmallWindowCoordinator.h"
#import "Runtime/MFLiveObjects.h"

NSErrorDomain const MFSmallWindowErrorDomain = @"com.xcode.meiflow.small-window";

@interface MFSmallWindowCoordinator ()

@property (nonatomic, strong) id<MFSceneSessionProviding> sessionProvider;
@property (nonatomic, strong) id<MFSmallWindowPresenting> presenter;
@property (nonatomic, assign, readwrite) MFSmallWindowState state;
@property (nonatomic, strong, readwrite, nullable) MFSmallWindowRequest *activeRequest;
@property (nonatomic, strong, readwrite, nullable) UIView *hostView;
@property (nonatomic, strong, readwrite, nullable) id<MFHostedSceneSession> activeSession;
@property (nonatomic, copy, nullable) MFSmallWindowOpenCompletion pendingOpenCompletion;
@property (nonatomic, assign) NSUInteger operationGeneration;
@property (nonatomic, assign) BOOL hostViewPresented;

@end

@implementation MFSmallWindowCoordinator
MF_LIVE_OBJECTS_TRACK(MFSmallWindowCoordinator)

- (instancetype)initWithSessionProvider:(id<MFSceneSessionProviding>)sessionProvider
                         presenter:(id<MFSmallWindowPresenting>)presenter {
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _sessionProvider = sessionProvider;
    _presenter = presenter;
    _state = MFSmallWindowStateClosed;
    return self;
}

- (NSError *)errorWithCode:(MFSmallWindowErrorCode)code
               description:(NSString *)description
            underlyingError:(NSError *)underlyingError {
    NSMutableDictionary<NSErrorUserInfoKey, id> *userInfo = [NSMutableDictionary dictionary];
    userInfo[NSLocalizedDescriptionKey] = description;
    if (underlyingError != nil) {
        userInfo[NSUnderlyingErrorKey] = underlyingError;
    }
    return [NSError errorWithDomain:MFSmallWindowErrorDomain
                               code:code
                           userInfo:userInfo];
}

- (BOOL)transitionToState:(MFSmallWindowState)state error:(NSError **)error {
    if (!MFSmallWindowCanTransition(self.state, state)) {
        if (error != NULL) {
            *error = [self errorWithCode:MFSmallWindowErrorInvalidStateTransition
                             description:[NSString stringWithFormat:@"Illegal small-window transition %lu -> %lu",
                                                                       (unsigned long)self.state,
                                                                       (unsigned long)state]
                          underlyingError:nil];
        }
        return NO;
    }
    self.state = state;
    return YES;
}

- (void)openRequest:(MFSmallWindowRequest *)request
          completion:(MFSmallWindowOpenCompletion)completion {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self openRequest:request completion:completion];
        });
        return;
    }

    if (![request isValid]) {
        completion(nil, [self errorWithCode:MFSmallWindowErrorInvalidRequest
                                description:@"Small-window request is missing its request or bundle identifier."
                             underlyingError:nil]);
        return;
    }
    if (self.state != MFSmallWindowStateClosed) {
        completion(nil, [self errorWithCode:MFSmallWindowErrorBusy
                                description:@"A small-window request is already active."
                             underlyingError:nil]);
        return;
    }

    NSError *transitionError = nil;
    if (![self transitionToState:MFSmallWindowStateOpening error:&transitionError]) {
        completion(nil, transitionError);
        return;
    }

    self.operationGeneration += 1;
    NSUInteger generation = self.operationGeneration;
    self.activeRequest = request;
    self.pendingOpenCompletion = completion;

    __weak typeof(self) weakSelf = self;
    if ([self.sessionProvider respondsToSelector:@selector(setStartupPresentationHandler:)]) {
        [self.sessionProvider setStartupPresentationHandler:^BOOL(UIView *view) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!NSThread.isMainThread || self == nil ||
                generation != self.operationGeneration ||
                self.state != MFSmallWindowStateOpening ||
                self.activeRequest != request ||
                ![self.presenter respondsToSelector:@selector(stageNativeStartupView:forRequest:error:)]) return NO;
            BOOL attached = [self.presenter stageNativeStartupView:view forRequest:request error:NULL];
            // Failure/cancellation must detach this visual even before a real
            // hosted session has been returned by the provider.
            if (attached) self.hostViewPresented = YES;
            return attached;
        }];
    }
    if ([self.sessionProvider respondsToSelector:@selector(setPreparedPresentationHandler:)]) {
        [self.sessionProvider setPreparedPresentationHandler:^BOOL(UIView *view) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!NSThread.isMainThread || self == nil || generation != self.operationGeneration ||
                self.state != MFSmallWindowStateOpening || self.activeRequest != request ||
                ![self.presenter respondsToSelector:@selector(stagePreparedHostView:forRequest:error:)]) return NO;
            BOOL staged = [self.presenter stagePreparedHostView:view forRequest:request error:NULL];
            if (staged) { self.hostViewPresented = YES; self.hostView = view; }
            return staged;
        }];
    }
    [self.sessionProvider prepareSessionForRequest:request
                                       completion:^(id<MFHostedSceneSession> session,
                                                    NSError *error) {
        dispatch_block_t finishPreparation = ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (self == nil || generation != self.operationGeneration) {
                if (session != nil) {
                    [session closeWithCompletion:^(__unused NSError *closeError) {}];
                }
                return;
            }
            if (error != nil || session == nil) {
                [self failOpeningWithCode:MFSmallWindowErrorScenePreparationFailed
                              description:@"The target App scene session could not become ready."
                           underlyingError:error];
                return;
            }

            self.activeSession = session;
            UIView *hostView = session.hostView;
            if (hostView == nil) {
                [self failOpeningWithCode:MFSmallWindowErrorHostViewUnavailable
                              description:@"The ready Scene session did not provide a host view."
                           underlyingError:nil];
                return;
            }

            BOOL alreadyMounted = self.hostViewPresented && self.hostView == hostView && hostView.window != nil;
            self.hostView = hostView;
            NSError *presentationError = nil;
            if (!alreadyMounted && ![self.presenter attachHostView:hostView
                                     forRequest:request
                                          error:&presentationError]) {
                [self.presenter detachHostViewForRequest:request];
                [self failOpeningWithCode:MFSmallWindowErrorPresentationFailed
                              description:@"The prepared scene could not be attached to the small-window shell."
                           underlyingError:presentationError];
                return;
            }
            self.hostViewPresented = YES;
            NSError *revealError = nil;
            if ([self.presenter respondsToSelector:
                    @selector(revealHostViewForRequest:error:)] &&
                ![self.presenter revealHostViewForRequest:request
                                                    error:&revealError]) {
                [self failOpeningWithCode:MFSmallWindowErrorPresentationFailed
                              description:
                    @"The prepared small-window shell could not be revealed."
                           underlyingError:revealError];
                return;
            }
            NSError *interactiveError = nil;
            if (![self transitionToState:MFSmallWindowStateLightweight
                                   error:&interactiveError]) {
                [self failOpeningWithCode:
                    MFSmallWindowErrorInvalidStateTransition
                              description:
                    @"The prepared scene could not enter interactive state."
                           underlyingError:interactiveError];
                return;
            }

            MFSmallWindowOpenCompletion callback = self.pendingOpenCompletion;
            self.pendingOpenCompletion = nil;
            if (callback != nil) {
                callback(hostView, nil);
            }
        };
        // Only an exact pre-mounted receiver completes within this activation
        // commit. Cold and ordinary providers keep asynchronous delivery.
        __strong typeof(weakSelf) current = weakSelf;
        BOOL exactPremount = NSThread.isMainThread && session != nil &&
            current.hostViewPresented && current.hostView == session.hostView;
        if (exactPremount) finishPreparation();
        else dispatch_async(dispatch_get_main_queue(), finishPreparation);
    }];
}

- (void)failOpeningWithCode:(MFSmallWindowErrorCode)code
                 description:(NSString *)description
              underlyingError:(NSError *)underlyingError {
    MFSmallWindowRequest *request = self.activeRequest;
    if (self.hostViewPresented && request != nil) {
        [self.presenter detachHostViewForRequest:request];
    }
    self.hostViewPresented = NO;
    id<MFHostedSceneSession> session = self.activeSession;
    self.activeSession = nil;
    if (self.state == MFSmallWindowStateOpening) {
        [self transitionToState:MFSmallWindowStateClosing error:NULL];
    }
    self.hostView = nil;
    self.activeRequest = nil;
    MFSmallWindowOpenCompletion callback = self.pendingOpenCompletion;
    self.pendingOpenCompletion = nil;
    NSError *openingError = [self errorWithCode:code
                                     description:description
                                  underlyingError:underlyingError];
    void (^finishFailure)(void) = ^{
        if (self.state == MFSmallWindowStateClosing) {
            [self transitionToState:MFSmallWindowStateClosed error:NULL];
        }
        if (callback != nil) {
            callback(nil, openingError);
        }
    };
    if (session == nil) {
        finishFailure();
        return;
    }
    [session closeWithCompletion:^(__unused NSError *closeError) {
        dispatch_async(dispatch_get_main_queue(), finishFailure);
    }];
}

- (BOOL)minimizeWithError:(NSError **)error {
    if (!MFSmallWindowCanTransition(self.state,
                                    MFSmallWindowStateMini)) {
        return [self transitionToState:MFSmallWindowStateMini error:error];
    }
    if (self.activeRequest == nil ||
        ![self.presenter respondsToSelector:
            @selector(minimizeHostViewForRequest:error:)]) {
        if (error != NULL) {
            *error = [self errorWithCode:MFSmallWindowErrorPresentationFailed
                             description:@"The presenter cannot minimize the active host view."
                          underlyingError:nil];
        }
        return NO;
    }
    NSError *presentationError = nil;
    if (![self.presenter minimizeHostViewForRequest:self.activeRequest
                                              error:&presentationError]) {
        if (error != NULL) {
            *error = presentationError;
        }
        return NO;
    }
    return [self transitionToState:MFSmallWindowStateMini error:error];
}

- (BOOL)restoreLightweightWithError:(NSError **)error {
    if (!MFSmallWindowCanTransition(self.state,
                                    MFSmallWindowStateLightweight)) {
        return [self transitionToState:MFSmallWindowStateLightweight error:error];
    }
    if (self.activeRequest == nil ||
        ![self.presenter respondsToSelector:
            @selector(restoreLightweightHostViewForRequest:error:)]) {
        if (error != NULL) {
            *error = [self errorWithCode:MFSmallWindowErrorPresentationFailed
                             description:@"The presenter cannot restore the mounted Mini host to Lightweight."
                          underlyingError:nil];
        }
        return NO;
    }
    NSError *presentationError = nil;
    if (![self.presenter restoreLightweightHostViewForRequest:self.activeRequest
                                                        error:&presentationError]) {
        if (error != NULL) {
            *error = presentationError;
        }
        return NO;
    }
    return [self transitionToState:MFSmallWindowStateLightweight error:error];
}

- (BOOL)restoreMinimizedWithError:(NSError **)error {
    if (!MFSmallWindowCanTransition(self.state,
                                    MFSmallWindowStateMini)) {
        return [self transitionToState:MFSmallWindowStateMini error:error];
    }
    if (self.activeRequest == nil ||
        ![self.presenter respondsToSelector:
            @selector(restoreMinimizedHostViewForRequest:error:)]) {
        if (error != NULL) {
            *error = [self errorWithCode:MFSmallWindowErrorPresentationFailed
                             description:@"The presenter cannot restore the edge-hidden host view to its mounted state."
                          underlyingError:nil];
        }
        return NO;
    }
    NSError *presentationError = nil;
    if (![self.presenter restoreMinimizedHostViewForRequest:self.activeRequest
                                                       error:&presentationError]) {
        if (error != NULL) {
            *error = presentationError;
        }
        return NO;
    }
    return [self transitionToState:MFSmallWindowStateMini error:error];
}

- (BOOL)hideAtEdgeWithError:(NSError **)error {
    if (!MFSmallWindowCanTransition(self.state,
                                    MFSmallWindowStateEdgeHidden)) {
        return [self transitionToState:MFSmallWindowStateEdgeHidden error:error];
    }
    if (self.activeRequest == nil ||
        ![self.presenter respondsToSelector:
            @selector(hideHostViewAtEdgeForRequest:error:)]) {
        if (error != NULL) {
            *error = [self errorWithCode:MFSmallWindowErrorPresentationFailed
                             description:@"The presenter cannot hide the active host view at an edge."
                          underlyingError:nil];
        }
        return NO;
    }
    NSError *presentationError = nil;
    if (![self.presenter hideHostViewAtEdgeForRequest:self.activeRequest
                                                error:&presentationError]) {
        if (error != NULL) {
            *error = presentationError;
        }
        return NO;
    }
    return [self transitionToState:MFSmallWindowStateEdgeHidden error:error];
}

- (void)rebindActiveSurfaceWithCompletion:
        (MFSmallWindowSurfaceRebindCompletion)completion {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self rebindActiveSurfaceWithCompletion:completion];
        });
        return;
    }
    id<MFHostedSceneSession> session = self.activeSession;
    MFSmallWindowRequest *request = self.activeRequest;
    BOOL presentationStateAllowsRebind =
        self.state == MFSmallWindowStateLightweight ||
        self.state == MFSmallWindowStateMini ||
        self.state == MFSmallWindowStateEdgeHidden;
    if (!presentationStateAllowsRebind || session == nil || request == nil ||
        ![session respondsToSelector:
            @selector(preserveApplicationTaskWithCompletion:)] ||
        ![self.presenter respondsToSelector:
            @selector(replaceHostView:forRequest:error:)]) {
        if (completion != nil) {
            completion([self errorWithCode:MFSmallWindowErrorPresentationFailed
                               description:@"The active Scene session cannot rebind its presentation surface."
                            underlyingError:nil]);
        }
        return;
    }
    NSUInteger generation = self.operationGeneration;
    id expectedScene = [session respondsToSelector:@selector(sceneObject)] ?
        session.sceneObject : nil;
    id expectedHandle =
        [session respondsToSelector:@selector(sceneHandleObject)] ?
            session.sceneHandleObject : nil;
    id expectedApplication =
        [session respondsToSelector:@selector(applicationObject)] ?
            session.applicationObject : nil;
    NSDictionary<NSString *, id> *expectedSnapshot =
        [session respondsToSelector:@selector(diagnosticSnapshot)] ?
            session.diagnosticSnapshot : @{};
    NSString *expectedClientProcessToken =
        [expectedSnapshot[@"presentationReadiness"]
            isKindOfClass:NSDictionary.class] ?
            expectedSnapshot[@"presentationReadiness"][@"clientProcessToken"] :
            @"";
    if (expectedScene == nil || expectedHandle == nil ||
        expectedApplication == nil || expectedClientProcessToken.length == 0) {
        if (completion != nil) {
            completion([self errorWithCode:MFSmallWindowErrorPresentationFailed
                               description:@"The active Scene identity was incomplete before owner recovery."
                            underlyingError:nil]);
        }
        return;
    }
    __weak typeof(self) weakSelf = self;
    [session preserveApplicationTaskWithCompletion:^(NSError *preserveError) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (self == nil || generation != self.operationGeneration ||
                self.activeSession != session || self.activeRequest != request) {
                if (completion != nil) {
                    completion([self errorWithCode:MFSmallWindowErrorCancelled
                                       description:@"The surface rebind was superseded by another small-window operation."
                                    underlyingError:nil]);
                }
                return;
            }
            if (preserveError != nil) {
                if (completion != nil) {
                    completion([self errorWithCode:MFSmallWindowErrorPresentationFailed
                                       description:@"The old floating presenter could not be released while preserving the App task."
                                    underlyingError:preserveError]);
                }
                return;
            }
            [self.sessionProvider prepareSessionForRequest:request
                                               completion:^(id<MFHostedSceneSession> replacementSession,
                                                            NSError *sessionError) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    __strong typeof(weakSelf) self = weakSelf;
                    if (self == nil || generation != self.operationGeneration ||
                        self.activeSession != session ||
                        self.activeRequest != request) {
                        if (replacementSession != nil) {
                            [replacementSession closeWithCompletion:
                                ^(__unused NSError *closeError) {}];
                        }
                        if (completion != nil) {
                            completion([self errorWithCode:
                                MFSmallWindowErrorCancelled
                                               description:@"The same-Scene owner recovery was superseded by another small-window operation."
                                            underlyingError:nil]);
                        }
                        return;
                    }
                    UIView *hostView = replacementSession.hostView;
                    NSDictionary<NSString *, id> *replacementSnapshot =
                        [replacementSession respondsToSelector:
                            @selector(diagnosticSnapshot)] ?
                            replacementSession.diagnosticSnapshot : @{};
                    NSDictionary<NSString *, id> *replacementReadiness =
                        [replacementSnapshot[@"presentationReadiness"]
                            isKindOfClass:NSDictionary.class] ?
                            replacementSnapshot[@"presentationReadiness"] : @{};
                    NSString *replacementClientProcessToken =
                        [replacementReadiness[@"clientProcessToken"]
                            isKindOfClass:NSString.class] ?
                            replacementReadiness[@"clientProcessToken"] : @"";
                    BOOL exactTaskIdentity = replacementSession != nil &&
                        [replacementSession respondsToSelector:
                            @selector(sceneObject)] &&
                        replacementSession.sceneObject == expectedScene &&
                        [replacementSession respondsToSelector:
                            @selector(sceneHandleObject)] &&
                        replacementSession.sceneHandleObject == expectedHandle &&
                        [replacementSession respondsToSelector:
                            @selector(applicationObject)] &&
                        replacementSession.applicationObject ==
                            expectedApplication &&
                        [replacementClientProcessToken isEqualToString:
                            expectedClientProcessToken];
                    if (sessionError != nil || hostView == nil ||
                        !exactTaskIdentity) {
                        if (replacementSession != nil) {
                            [replacementSession closeWithCompletion:
                                ^(__unused NSError *closeError) {}];
                        }
                        if (completion != nil) {
                            completion([self errorWithCode:
                                MFSmallWindowErrorPresentationFailed
                                               description:exactTaskIdentity ?
                                @"The same Scene owner recovery did not return a replacement presentation view." :
                                @"The owner recovery did not preserve the exact App Scene, handle, and process."
                                            underlyingError:sessionError]);
                        }
                        return;
                    }
                    NSError *replacementError = nil;
                    if (![self.presenter replaceHostView:hostView
                                              forRequest:request
                                                   error:&replacementError]) {
                        [replacementSession closeWithCompletion:
                            ^(__unused NSError *closeError) {}];
                        if (completion != nil) {
                            completion([self errorWithCode:
                                MFSmallWindowErrorPresentationFailed
                                               description:@"The Flyme shell rejected the recovered Scene presentation view."
                                            underlyingError:replacementError]);
                        }
                        return;
                    }
                    self.activeSession = replacementSession;
                    self.hostView = hostView;
                    self.hostViewPresented = YES;
                    if (completion != nil) {
                        completion(nil);
                    }
                });
            }];
        });
    }];
}

- (void)replaceActiveSessionUsingProvider:(id<MFSceneSessionProviding>)provider
                               completion:(MFSmallWindowSurfaceRebindCompletion)completion {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self replaceActiveSessionUsingProvider:provider completion:completion];
        });
        return;
    }
    id<MFHostedSceneSession> session = self.activeSession;
    MFSmallWindowRequest *request = self.activeRequest;
    BOOL presentationStateAllowsReplacement =
        self.state == MFSmallWindowStateLightweight ||
        self.state == MFSmallWindowStateMini ||
        self.state == MFSmallWindowStateEdgeHidden;
    // B26 (442): a presenter swap keeps the exact Scene foreground. The
    // keep-alive close (window closes, App task survives) is only the fallback
    // for a session without the replacement contract.
    BOOL replacementClose = [session respondsToSelector:
        @selector(releasePresenterForReplacementWithCompletion:)];
    if (provider == nil || !presentationStateAllowsReplacement || session == nil ||
        request == nil ||
        (!replacementClose &&
         ![session respondsToSelector:@selector(preserveApplicationTaskWithCompletion:)]) ||
        ![session respondsToSelector:@selector(sceneObject)] ||
        ![session respondsToSelector:@selector(sceneHandleObject)] ||
        ![self.presenter respondsToSelector:@selector(replaceHostView:forRequest:error:)]) {
        if (completion != nil) {
            completion([self errorWithCode:MFSmallWindowErrorPresentationFailed
                               description:@"The active Scene session cannot be replaced through another provider."
                            underlyingError:nil]);
        }
        return;
    }
    NSUInteger generation = self.operationGeneration;
    id expectedScene = session.sceneObject;
    id expectedHandle = session.sceneHandleObject;
    NSDictionary<NSString *, id> *expectedSnapshot =
        [session respondsToSelector:@selector(diagnosticSnapshot)] ? session.diagnosticSnapshot : @{};
    NSString *expectedProcessToken =
        [expectedSnapshot[@"clientProcessToken"] isKindOfClass:NSString.class] ?
            expectedSnapshot[@"clientProcessToken"] : @"";
    if (expectedScene == nil || expectedHandle == nil || expectedProcessToken.length == 0) {
        if (completion != nil) {
            completion([self errorWithCode:MFSmallWindowErrorPresentationFailed
                               description:@"The active Scene identity was incomplete before the presenter replacement."
                            underlyingError:nil]);
        }
        return;
    }
    __weak typeof(self) weakSelf = self;
    void (^releasePresenter)(MFHostedSceneSessionCloseCompletion) =
        ^(MFHostedSceneSessionCloseCompletion releaseCompletion) {
            if (replacementClose) {
                [session releasePresenterForReplacementWithCompletion:releaseCompletion];
            } else {
                [session preserveApplicationTaskWithCompletion:releaseCompletion];
            }
        };
    // 447 (B26): make before break. The hand-over presenter is what carries the
    // Scene's RunningBoard visibility; invalidating it before the whole-Scene
    // presenter existed left the App "in background" for mediaserverd, which
    // interrupted a running camera (VideoDeviceNotAvailableInBackground) and
    // never resumed it (device, 2026-10-20). The replacement presenter is
    // prepared and identity-checked first; only then is the old presenter
    // released, and the shell swaps the host views in one transaction. A
    // failed preparation leaves the old session untouched.
    [provider prepareSessionForRequest:request
                            completion:^(id<MFHostedSceneSession> replacementSession, NSError *sessionError) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            void (^discardReplacement)(void) = ^{
                if (replacementSession != nil) {
                    [replacementSession closeWithCompletion:^(__unused NSError *closeError) {}];
                }
            };
            if (self == nil || generation != self.operationGeneration ||
                self.activeSession != session || self.activeRequest != request) {
                discardReplacement();
                if (completion != nil) {
                    completion([self errorWithCode:MFSmallWindowErrorCancelled
                                       description:@"The presenter replacement was superseded by another small-window operation."
                                    underlyingError:nil]);
                }
                return;
            }
            UIView *hostView = replacementSession.hostView;
            NSDictionary<NSString *, id> *replacementSnapshot =
                [replacementSession respondsToSelector:@selector(diagnosticSnapshot)] ?
                    replacementSession.diagnosticSnapshot : @{};
            NSString *replacementProcessToken =
                [replacementSnapshot[@"clientProcessToken"] isKindOfClass:NSString.class] ?
                    replacementSnapshot[@"clientProcessToken"] : @"";
            BOOL exactIdentity = replacementSession != nil &&
                [replacementSession respondsToSelector:@selector(sceneObject)] &&
                replacementSession.sceneObject == expectedScene &&
                [replacementSession respondsToSelector:@selector(sceneHandleObject)] &&
                replacementSession.sceneHandleObject == expectedHandle &&
                [replacementProcessToken isEqualToString:expectedProcessToken];
            if (sessionError != nil || hostView == nil || !exactIdentity) {
                discardReplacement();
                if (completion != nil) {
                    completion([self errorWithCode:MFSmallWindowErrorPresentationFailed
                                       description:exactIdentity ?
                        @"The replacement provider returned no presentation view." :
                        @"The replacement did not preserve the exact App Scene, handle and process."
                                    underlyingError:sessionError]);
                }
                return;
            }
            releasePresenter(^(NSError *preserveError) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    __strong typeof(weakSelf) self = weakSelf;
                    if (self == nil || generation != self.operationGeneration ||
                        self.activeSession != session || self.activeRequest != request) {
                        discardReplacement();
                        if (completion != nil) {
                            completion([self errorWithCode:MFSmallWindowErrorCancelled
                                               description:@"The presenter replacement was superseded by another small-window operation."
                                            underlyingError:nil]);
                        }
                        return;
                    }
                    if (preserveError != nil) {
                        discardReplacement();
                        if (completion != nil) {
                            completion([self errorWithCode:MFSmallWindowErrorPresentationFailed
                                               description:@"The hand-over presenter could not be released while preserving the App task."
                                            underlyingError:preserveError]);
                        }
                        return;
                    }
                    NSError *replacementError = nil;
                    if (![self.presenter replaceHostView:hostView forRequest:request error:&replacementError]) {
                        discardReplacement();
                        if (completion != nil) {
                            completion([self errorWithCode:MFSmallWindowErrorPresentationFailed
                                               description:@"The shell rejected the replacement presentation view."
                                            underlyingError:replacementError]);
                        }
                        return;
                    }
                    self.sessionProvider = provider;
                    self.activeSession = replacementSession;
                    self.hostView = hostView;
                    self.hostViewPresented = YES;
                    if (completion != nil) completion(nil);
                });
            });
        });
    }];
}

- (void)refreshOpeningNativeOrientationSurfaceWithCompletion:
        (MFSmallWindowSurfaceRebindCompletion)completion {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self refreshOpeningNativeOrientationSurfaceWithCompletion:
                completion];
        });
        return;
    }
    id<MFHostedSceneSession> session = self.activeSession;
    MFSmallWindowRequest *request = self.activeRequest;
    if (self.state != MFSmallWindowStateLightweight || session == nil ||
        request == nil || !self.hostViewPresented ||
        ![session respondsToSelector:
            @selector(refreshOpeningPresentationWithCompletion:)] ||
        ![self.presenter respondsToSelector:
            @selector(replaceHostView:forRequest:error:)]) {
        if (completion != nil) {
            completion([self errorWithCode:MFSmallWindowErrorPresentationFailed
                               description:@"The staged Scene cannot refresh its opening presenter."
                            underlyingError:nil]);
        }
        return;
    }
    NSUInteger generation = self.operationGeneration;
    id expectedScene = [session respondsToSelector:@selector(sceneObject)] ?
        session.sceneObject : nil;
    id expectedHandle = [session respondsToSelector:
        @selector(sceneHandleObject)] ? session.sceneHandleObject : nil;
    id expectedApplication = [session respondsToSelector:
        @selector(applicationObject)] ? session.applicationObject : nil;
    NSDictionary<NSString *, id> *beforeSnapshot =
        [session respondsToSelector:@selector(diagnosticSnapshot)] ?
            session.diagnosticSnapshot : @{};
    NSDictionary<NSString *, id> *beforeReadiness =
        [beforeSnapshot[@"presentationReadiness"]
            isKindOfClass:NSDictionary.class] ?
            beforeSnapshot[@"presentationReadiness"] : @{};
    NSString *expectedClientProcessToken =
        [beforeReadiness[@"clientProcessToken"]
            isKindOfClass:NSString.class] ?
            beforeReadiness[@"clientProcessToken"] : @"";
    if (expectedScene == nil || expectedHandle == nil ||
        expectedApplication == nil || expectedClientProcessToken.length == 0) {
        if (completion != nil) {
            completion([self errorWithCode:MFSmallWindowErrorPresentationFailed
                               description:@"The opening presenter identity is incomplete."
                            underlyingError:nil]);
        }
        return;
    }

    __weak typeof(self) weakSelf = self;
    [session refreshOpeningPresentationWithCompletion:
        ^(UIView *replacementHost, NSError *refreshError) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (self == nil || generation != self.operationGeneration ||
                self.activeSession != session ||
                self.activeRequest != request) {
                if (completion != nil) {
                    completion([self errorWithCode:MFSmallWindowErrorCancelled
                                       description:@"The opening presenter refresh was superseded."
                                    underlyingError:nil]);
                }
                return;
            }
            NSDictionary<NSString *, id> *afterSnapshot =
                session.diagnosticSnapshot ?: @{};
            NSDictionary<NSString *, id> *afterReadiness =
                [afterSnapshot[@"presentationReadiness"]
                    isKindOfClass:NSDictionary.class] ?
                    afterSnapshot[@"presentationReadiness"] : @{};
            NSString *observedClientProcessToken =
                [afterReadiness[@"clientProcessToken"]
                    isKindOfClass:NSString.class] ?
                    afterReadiness[@"clientProcessToken"] : @"";
            BOOL exactIdentity = refreshError == nil &&
                replacementHost != nil &&
                session.sceneObject == expectedScene &&
                session.sceneHandleObject == expectedHandle &&
                session.applicationObject == expectedApplication &&
                [observedClientProcessToken isEqualToString:
                    expectedClientProcessToken];
            if (!exactIdentity) {
                if (completion != nil) {
                    completion([self errorWithCode:
                        MFSmallWindowErrorPresentationFailed
                                       description:@"The opening presenter refresh did not preserve the exact App task."
                                    underlyingError:refreshError]);
                }
                return;
            }
            NSError *replacementError = nil;
            if (![self.presenter replaceHostView:replacementHost
                                      forRequest:request
                                           error:&replacementError]) {
                if (completion != nil) {
                    completion([self errorWithCode:
                        MFSmallWindowErrorPresentationFailed
                                       description:@"The staged shell rejected the refreshed native host."
                                    underlyingError:replacementError]);
                }
                return;
            }
            self.hostView = replacementHost;
            self.hostViewPresented = YES;
            if (completion != nil) {
                completion(nil);
            }
        });
    }];
}

- (void)closeWithCompletion:(MFSmallWindowCloseCompletion)completion {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self closeWithCompletion:completion];
        });
        return;
    }
    if (self.state == MFSmallWindowStateClosed) {
        if (completion != nil) {
            completion(nil);
        }
        return;
    }
    if (self.state == MFSmallWindowStateClosing) {
        if (completion != nil) {
            completion([self errorWithCode:MFSmallWindowErrorBusy
                                description:@"The small window is already closing."
                             underlyingError:nil]);
        }
        return;
    }

    NSError *transitionError = nil;
    if (![self transitionToState:MFSmallWindowStateClosing error:&transitionError]) {
        if (completion != nil) {
            completion(transitionError);
        }
        return;
    }

    self.operationGeneration += 1;
    MFSmallWindowRequest *request = self.activeRequest;
    if (self.hostViewPresented && request != nil) {
        [self.presenter detachHostViewForRequest:request];
    }
    self.hostViewPresented = NO;
    self.hostView = nil;
    self.activeRequest = nil;

    MFSmallWindowOpenCompletion openCallback = self.pendingOpenCompletion;
    self.pendingOpenCompletion = nil;
    if (openCallback != nil) {
        openCallback(nil, [self errorWithCode:MFSmallWindowErrorCancelled
                                  description:@"The small-window request was cancelled."
                               underlyingError:nil]);
    }
    id<MFHostedSceneSession> session = self.activeSession;
    self.activeSession = nil;
    void (^finishClose)(NSError *) = ^(NSError *sessionError) {
        [self transitionToState:MFSmallWindowStateClosed error:NULL];
        if (completion != nil) {
            completion(sessionError);
        }
    };
    if (session == nil) {
        if ([self.sessionProvider respondsToSelector:@selector(cancelPreparationWithCompletion:)]) {
            [self.sessionProvider cancelPreparationWithCompletion:finishClose];
        } else {
            finishClose(nil);
        }
        return;
    }
    [session closeWithCompletion:^(NSError *sessionError) {
        dispatch_async(dispatch_get_main_queue(), ^{
            finishClose(sessionError);
        });
    }];
}

- (void)closePreservingApplicationTaskWithCompletion:
        (void (^)(id<MFHostedSceneSession> _Nullable preservedSession,
                  NSError * _Nullable error))completion {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self closePreservingApplicationTaskWithCompletion:completion];
        });
        return;
    }
    id<MFHostedSceneSession> session = self.activeSession;
    MFSmallWindowState originState = self.state;
    BOOL floatingState = originState == MFSmallWindowStateLightweight ||
        originState == MFSmallWindowStateMini ||
        originState == MFSmallWindowStateEdgeHidden;
    if (!floatingState || session == nil ||
        ![session respondsToSelector:
            @selector(preserveApplicationTaskWithCompletion:)]) {
        if (completion != nil) {
            completion(nil, [self errorWithCode:MFSmallWindowErrorBusy
                                     description:@"The current Scene cannot enter the keep-alive close path."
                                  underlyingError:nil]);
        }
        return;
    }
    NSError *transitionError = nil;
    if (![self transitionToState:MFSmallWindowStateClosing
                           error:&transitionError]) {
        if (completion != nil) {
            completion(nil, transitionError);
        }
        return;
    }

    self.operationGeneration += 1;
    MFSmallWindowRequest *request = self.activeRequest;
    if (self.hostViewPresented && request != nil) {
        [self.presenter detachHostViewForRequest:request];
    }
    // Visual close is an immediate, irreversible user contract. Scene
    // backgrounding continues after the Shell is gone and may fail closed,
    // but it must never leave an empty black Shell onscreen.
    self.hostViewPresented = NO;
    self.hostView = nil;
    self.activeRequest = nil;
    self.pendingOpenCompletion = nil;
    [session preserveApplicationTaskWithCompletion:^(NSError *sessionError) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self.activeSession = nil;
            [self transitionToState:MFSmallWindowStateClosed error:NULL];
            if (completion != nil) {
                completion(sessionError == nil ? session : nil,
                           sessionError);
            }
        });
    }];
}

- (void)closeAfterWorkspaceCommitWithCompletion:
        (void (^)(id<MFHostedSceneSession> _Nullable preservedSession,
                  NSError * _Nullable error))completion {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self closeAfterWorkspaceCommitWithCompletion:completion];
        });
        return;
    }

    id<MFHostedSceneSession> session = self.activeSession;
    MFSmallWindowRequest *request = self.activeRequest;
    BOOL floatingState = self.state == MFSmallWindowStateLightweight ||
        self.state == MFSmallWindowStateMini ||
        self.state == MFSmallWindowStateEdgeHidden;
    if (!floatingState || session == nil || request == nil ||
        ![session respondsToSelector:@selector(
            relinquishFloatingPresenterAfterWorkspaceCommitWithCompletion:)]) {
        if (completion != nil) {
            completion(nil, [self errorWithCode:
                                      MFSmallWindowErrorInvalidStateTransition
                                     description:
                @"Workspace-committed cleanup requires an active floating Scene session."
                                  underlyingError:nil]);
        }
        return;
    }
    NSError *transitionError = nil;
    if (![self transitionToState:MFSmallWindowStateClosing
                           error:&transitionError]) {
        if (completion != nil) {
            completion(nil, transitionError);
        }
        return;
    }

    self.operationGeneration += 1;
    NSUInteger cleanupGeneration=self.operationGeneration;
    id<MFSmallWindowPresenting> sourcePresenter=self.presenter;
    BOOL hadVisibleHost=self.hostViewPresented;
    __block NSError *shellDetachError=nil;
    __block BOOL finishDelivered=NO;
    MFSmallWindowOpenCompletion openCallback = self.pendingOpenCompletion;
    self.pendingOpenCompletion = nil;
    void (^finishRelease)(NSError *)=^(NSError *sessionError) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (finishDelivered) return;
            finishDelivered=YES;
            if (self.operationGeneration!=cleanupGeneration || self.activeSession!=session) {
                if (completion) completion(session,[self errorWithCode:MFSmallWindowErrorCancelled
                    description:@"An obsolete Workspace cleanup cannot clear the current Scene."
                    underlyingError:sessionError]);
                return;
            }
            // Workspace ownership is already authoritative. Cleanup failure
            // is diagnostic only and must never restore the floating surface.
            self.hostViewPresented = NO;
            self.hostView = nil;
            self.activeRequest = nil;
            self.pendingOpenCompletion = nil;
            self.activeSession = nil;
            [self transitionToState:MFSmallWindowStateClosed error:NULL];
            if (completion != nil) {
                completion(session, sessionError ?: shellDetachError);
            }
        });
    };
    dispatch_block_t transfer=^{
        // Let the prepared native target acquire the remote layer BEFORE the
        // old shell disappears, in the same UIKit transaction where possible.
        @try {
            [session relinquishFloatingPresenterAfterWorkspaceCommitWithCompletion:finishRelease];
        } @catch (NSException *exception) {
            finishRelease([self errorWithCode:MFSmallWindowErrorPresentationFailed
                description:exception.reason ?: @"Native presentation release raised an exception."
                underlyingError:nil]);
        }
        @try {
            if (hadVisibleHost) [sourcePresenter detachHostViewForRequest:request];
        } @catch (NSException *exception) {
            shellDetachError=[self errorWithCode:MFSmallWindowErrorPresentationFailed
                description:exception.reason ?: @"Workspace shell detachment raised an exception."
                underlyingError:nil];
        }
        if (self.operationGeneration==cleanupGeneration && self.activeSession==session) {
            self.hostViewPresented=NO;self.hostView=nil;
        }
    };
    if ([sourcePresenter respondsToSelector:@selector(performWorkspaceVisualTransfer:)])
        [sourcePresenter performWorkspaceVisualTransfer:transfer];
    else transfer();
    if (openCallback) openCallback(nil,[self errorWithCode:MFSmallWindowErrorCancelled
        description:@"Workspace committed while the floating open callback was pending." underlyingError:nil]);
}

@end
