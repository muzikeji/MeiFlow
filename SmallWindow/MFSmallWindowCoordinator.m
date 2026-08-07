#import "MFSmallWindowCoordinator.h"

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
    [self.sessionProvider prepareSessionForRequest:request
                                       completion:^(id<MFHostedSceneSession> session,
                                                    NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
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

            self.hostView = hostView;
            NSError *presentationError = nil;
            if (![self.presenter attachHostView:hostView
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
            if (![self transitionToState:MFSmallWindowStateInteractive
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
        });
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
    return [self transitionToState:MFSmallWindowStateMinimized error:error];
}

- (BOOL)restoreInteractiveWithError:(NSError **)error {
    return [self transitionToState:MFSmallWindowStateInteractive error:error];
}

- (BOOL)enterFullscreenWithError:(NSError **)error {
    return [self transitionToState:MFSmallWindowStateFullscreen error:error];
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
        finishClose(nil);
        return;
    }
    [session closeWithCompletion:^(NSError *sessionError) {
        dispatch_async(dispatch_get_main_queue(), ^{
            finishClose(sessionError);
        });
    }];
}

@end
