#import "MFSceneSurfaceHandoffSessionProvider.h"
#import "Runtime/MFLiveObjects.h"
#import "MFOpenTimeline.h"

#import "MFSceneExecutionLease.h"
#import "MFScenePresentationLease.h"
#import "MFSceneSurfaceHandoff.h"
#import "MFSceneSurfaceHandoffRegistry.h"
#import "MFSceneSurfaceHandoffSession.h"
#import "MFSceneOwnerHandoffController.h"
#import "MFSceneSurfaceContainerView.h"
#import "MFSmallWindowRequest.h"

#import <objc/message.h>
#import <objc/runtime.h>
#include <string.h>

static NSErrorDomain const MFSceneSurfaceHandoffProviderErrorDomain =
    @"com.xcode.meiflow.scene-surface-handoff-provider";

static id MFHandoffProviderExactObjectGetter(id object,
                                             NSString *selectorName) {
    SEL selector = NSSelectorFromString(selectorName);
    Method method = object == nil ? NULL :
        class_getInstanceMethod([object class], selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    if (types == NULL || strcmp(types, "@16@0:8") != 0) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        return sendObject(object, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static id MFHandoffProviderExactClassObjectGetter(Class receiver,
                                                  NSString *selectorName) {
    SEL selector = NSSelectorFromString(selectorName);
    Method method = receiver == Nil ? NULL :
        class_getClassMethod(receiver, selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    if (types == NULL || strcmp(types, "@16@0:8") != 0) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        return sendObject(receiver, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

@interface MFSceneSurfaceHandoffSessionProvider ()
@property (nonatomic, strong) id expectedScene;
@property (nonatomic, strong) id expectedHandle;
@property (nonatomic, strong) id expectedClientProcess;
@property (nonatomic, assign) BOOL preparing;
@property (nonatomic, copy) MFSceneStartupPresentationHandler preparedPresentationHandler;
@property (nonatomic, strong) MFSceneSurfaceContainerView *preparedHost;
@end

@implementation MFSceneSurfaceHandoffSessionProvider
MF_LIVE_OBJECTS_TRACK(MFSceneSurfaceHandoffSessionProvider)

- (instancetype)initWithExpectedScene:(id)scene
                         expectedHandle:(id)handle
                  expectedClientProcess:(id)clientProcess {
    NSParameterAssert(scene != nil);
    NSParameterAssert(handle != nil);
    NSParameterAssert(clientProcess != nil);
    self = [super init];
    if (self != nil) {
        _expectedScene = scene;
        _expectedHandle = handle;
        _expectedClientProcess = clientProcess;
    }
    return self;
}

- (void)prepareSessionForRequest:(MFSmallWindowRequest *)request
                       completion:
        (MFSceneSessionPreparationCompletion)completion {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self prepareSessionForRequest:request completion:completion];
        });
        return;
    }
    if (self.preparing || !request.isValid) {
        completion(nil, [NSError errorWithDomain:
            MFSceneSurfaceHandoffProviderErrorDomain
            code:1
            userInfo:@{NSLocalizedDescriptionKey:
                @"The handoff provider is busy or the request is invalid."}]);
        return;
    }
    self.preparing = YES;
    __weak typeof(self) weakSelf = self;
    MFSceneSurfacePresentationPreparation preparation = nil;
    if (self.preparesPresentationBeforeActivation && self.preparedPresentationHandler != nil) {
        preparation = ^BOOL(id presenter, UIView *nativeView) {
            __strong typeof(weakSelf) current = weakSelf;
            if (!current || !current.preparing || current.preparedHost != nil ||
                MFHandoffProviderExactObjectGetter(current.expectedHandle, @"sceneIfExists") != current.expectedScene ||
                MFHandoffProviderExactObjectGetter(current.expectedScene, @"clientProcess") != current.expectedClientProcess ||
                MFHandoffProviderExactObjectGetter(presenter, @"scene") != current.expectedScene ||
                ![nativeView isKindOfClass:UIView.class] || nativeView.window != nil) return NO;
            MFSceneSurfaceContainerView *host = [[MFSceneSurfaceContainerView alloc] initWithPresentationView:nativeView];
            if (!host.orientationNormalizationSupported || !current.preparedPresentationHandler(host)) return NO;
            current.preparedHost = host;
            BOOL attached = nativeView.window != nil && nativeView.window == host.window;
            MFOpenTimelineMark(@"receiver-prepared");
            NSLog(@"[MeiFlow] native-receiver-prepared-v353 request=%@ scene=%p presenter=%p host=%p mounted=%d activated=0 inputAuthorized=0",
                request.requestIdentifier, (__bridge void *)current.expectedScene,
                (__bridge void *)presenter, (__bridge void *)host, attached);
            return attached;
        };
    }
    [[MFSceneSurfaceHandoffRegistry sharedRegistry]
        claimHandoffForScene:self.expectedScene
                     timeout:3.0
         preparePresentation:preparation
                  completion:^(MFSceneSurfaceHandoff *handoff,
                               NSError *claimError) {
        self.preparing = NO;
        id handleScene = MFHandoffProviderExactObjectGetter(
            self.expectedHandle, @"sceneIfExists");
        id clientProcess = MFHandoffProviderExactObjectGetter(
            self.expectedScene, @"clientProcess");
        id sceneIdentifier = MFHandoffProviderExactObjectGetter(
            self.expectedScene, @"identifier");
        BOOL exact = handoff != nil && handoff.claimed && !handoff.closed &&
            handoff.presentationLease.scene == self.expectedScene &&
            handoff.executionLease.scene == self.expectedScene &&
            handleScene == self.expectedScene &&
            clientProcess == self.expectedClientProcess &&
            [sceneIdentifier isKindOfClass:NSString.class] &&
            [sceneIdentifier length] > 0;
        if (self.preparedHost != nil) {
            exact = exact && self.preparedHost.presentationView == handoff.presentationLease.presentationView &&
                self.preparedHost.window != nil;
        }
        if (!exact) {
            self.preparedHost = nil;
            [handoff closeWithReason:@"provider-identity-rejected-v163"
                          completion:^(__unused NSError *error) {}];
            NSError *error = claimError ?: [NSError errorWithDomain:
                MFSceneSurfaceHandoffProviderErrorDomain
                code:2
                userInfo:@{NSLocalizedDescriptionKey:
                    @"The claimed handoff no longer matches the exact Scene identity."}];
            completion(nil, error);
            return;
        }
        id application = nil;
        id applicationController = MFHandoffProviderExactClassObjectGetter(
            NSClassFromString(@"SBApplicationController"),
            @"sharedInstance");
        Method lookupMethod = applicationController == nil ? NULL :
            class_getInstanceMethod([applicationController class],
                NSSelectorFromString(@"applicationWithBundleIdentifier:"));
        const char *lookupTypes = lookupMethod == NULL ? NULL :
            method_getTypeEncoding(lookupMethod);
        if (lookupTypes != NULL &&
            strcmp(lookupTypes, "@24@0:8@16") == 0) {
            @try {
                id (*sendObject)(id, SEL, id) = (void *)objc_msgSend;
                application = sendObject(
                    applicationController,
                    NSSelectorFromString(
                        @"applicationWithBundleIdentifier:"),
                    request.bundleIdentifier);
            } @catch (__unused NSException *exception) {
                application = nil;
            }
        }
        MFSceneSurfaceHandoffSession *session =
            [[MFSceneSurfaceHandoffSession alloc]
                initWithBundleIdentifier:request.bundleIdentifier
                                    scene:self.expectedScene
                              sceneHandle:self.expectedHandle
                            clientProcess:self.expectedClientProcess
                              application:application
                                  handoff:handoff
                             preparedHost:self.preparedHost];
        self.preparedHost = nil;
        MFSceneSurfaceContainerView *surfaceContainer =
            [session.hostView isKindOfClass:
                MFSceneSurfaceContainerView.class] ?
                (MFSceneSurfaceContainerView *)session.hostView : nil;
        MFOpenTimelineMark(@"session-ready");
        NSLog(@"[MeiFlow] small-window handoff stage=session-ready-v165 bundle=%@ scene=%p handle=%p process=%p handoff=%@ host=%p normalizationSupported=%d normalizationApplied=%d presentationTransform=%@ normalizationTransform=%@ makeBeforeBreak=1 legacyFallback=0",
              request.bundleIdentifier ?: @"",
              (__bridge void *)self.expectedScene,
              (__bridge void *)self.expectedHandle,
              (__bridge void *)self.expectedClientProcess,
              handoff.identifier ?: @"",
              (__bridge void *)session.hostView,
              surfaceContainer.orientationNormalizationSupported,
              surfaceContainer.orientationNormalizationApplied,
              NSStringFromCGAffineTransform(
                  surfaceContainer.presentationTransform),
              NSStringFromCGAffineTransform(
                  surfaceContainer.orientationNormalizationTransform));
        completion(session, nil);
    }];
    // Register the consumer first, then refresh bounded source preparation.
    // A fullscreen return may have assigned its native presenter while the old
    // floating handoff was still claimed; that skipped assignment is not reusable.
    if (self.preparing) {
        [[MFSceneOwnerHandoffController sharedController] refreshSourceForExactScene:self.expectedScene];
        // A ready source may predate this request and receive no new owner
        // assignment. The exact pending consumer owns activation; optional
        // visual-source capture must not leave it waiting for a nonexistent event.
        // Newly queued presenter construction runs before this activation turn.
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!self.preparing) return;
            MFSceneOwnerHandoffController *controller =
                [MFSceneOwnerHandoffController sharedController];
            BOOL claimed = [controller
                activatePreparedHandoffForExactScene:self.expectedScene];
            // An exact source whose App layers were rejected can never be
            // published; fail now instead of holding the user for the 3 s
            // waiter timeout before the same rollback (355).
            BOOL sourceRejected = !claimed && self.preparing &&
                [controller sourceRejectedForExactScene:self.expectedScene];
            NSLog(@"[MeiFlow] small-window handoff stage=consumer-prepared-activation scene=%p claimedSynchronously=%d stillPreparing=%d sourceRejected=%d",
                (__bridge void *)self.expectedScene, claimed, self.preparing, sourceRejected);
            if (sourceRejected) {
                [[MFSceneSurfaceHandoffRegistry sharedRegistry]
                    failPendingClaimForScene:self.expectedScene
                                      reason:@"exact-source-layers-unverified-v355"];
            }
        });
    }
}

@end
