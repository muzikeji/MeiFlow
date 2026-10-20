#import "MFSceneSurfaceHandoffSession.h"
#import "Runtime/MFLiveObjects.h"

#import "MFSceneExecutionLease.h"
#import "MFScenePresentationLease.h"
#import "MFSceneSystemBackgroundTransition.h"
#import "MFSceneSurfaceContainerView.h"
#import "MFSceneSurfaceHandoff.h"
#import "MFSmallWindowEnvironment.h"
#import "MFSceneOwnerHandoffController.h"

#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <string.h>

static NSString *MFHandoffSessionToken(id object) {
    return object == nil ? @"" :
        [NSString stringWithFormat:@"%p", (__bridge void *)object];
}

static id MFHandoffSessionExactObjectGetter(id object,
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

static NSUInteger MFHandoffSessionLayerCount(CALayer *root) {
    if (root == nil) {
        return 0;
    }
    NSUInteger count = 1;
    for (CALayer *layer in root.sublayers ?: @[]) {
        count += MFHandoffSessionLayerCount(layer);
    }
    return count;
}

@interface MFSceneSurfaceHandoffSession ()
@property (nonatomic, strong) MFScenePreservationResult *preservationResult;
@property (nonatomic, copy, readwrite) NSString *sessionIdentifier;
@property (nonatomic, copy, readwrite) NSString *bundleIdentifier;
@property (nonatomic, assign, readwrite) MFHostedSceneSessionPhase phase;
@property (nonatomic, strong, readwrite) UIView *hostView;
@property (nonatomic, strong) id scene;
@property (nonatomic, strong) id sceneHandle;
@property (nonatomic, strong) id clientProcess;
@property (nonatomic, strong, nullable) id application;
@property (nonatomic, strong) MFSceneSurfaceHandoff *handoff;
@property (nonatomic, copy) NSDictionary<NSString *, id>
    *backgroundTransitionDetails;
@end

@implementation MFSceneSurfaceHandoffSession
MF_LIVE_OBJECTS_TRACK(MFSceneSurfaceHandoffSession)

- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
                                    scene:(id)scene
                              sceneHandle:(id)sceneHandle
                            clientProcess:(id)clientProcess
                              application:(id)application
                                  handoff:(MFSceneSurfaceHandoff *)handoff {
    return [self initWithBundleIdentifier:bundleIdentifier scene:scene sceneHandle:sceneHandle
        clientProcess:clientProcess application:application handoff:handoff preparedHost:nil];
}

- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
                                    scene:(id)scene
                              sceneHandle:(id)sceneHandle
                            clientProcess:(id)clientProcess
                              application:(id)application
                                  handoff:(MFSceneSurfaceHandoff *)handoff
                             preparedHost:(MFSceneSurfaceContainerView *)preparedHost {
    NSParameterAssert(bundleIdentifier.length > 0);
    NSParameterAssert(scene != nil);
    NSParameterAssert(sceneHandle != nil);
    NSParameterAssert(clientProcess != nil);
    NSParameterAssert(handoff != nil && handoff.claimed);
    self = [super init];
    if (self != nil) {
        _sessionIdentifier = NSUUID.UUID.UUIDString;
        _bundleIdentifier = [bundleIdentifier copy];
        _scene = scene;
        _sceneHandle = sceneHandle;
        _clientProcess = clientProcess;
        _application = application;
        _handoff = handoff;
        NSParameterAssert(preparedHost == nil || preparedHost.presentationView == handoff.presentationLease.presentationView);
        _hostView = preparedHost ?: [[MFSceneSurfaceContainerView alloc]
            initWithPresentationView:
                handoff.presentationLease.presentationView];
        _phase = MFHostedSceneSessionPhaseReady;
    }
    return self;
}

- (id)sceneObject { return self.scene; }
- (id)sceneHandleObject { return self.sceneHandle; }
- (id)clientProcessObject { return self.clientProcess; }
- (id)scenePresenterObject {
    return self.handoff.presentationLease.presenter;
}
- (id)applicationObject { return self.application; }
- (NSString *)sceneIdentifierValue {
    id value = MFHandoffSessionExactObjectGetter(self.scene, @"identifier");
    return [value isKindOfClass:NSString.class] ? value : @"";
}
- (BOOL)sourceOwnerReleaseObserved {
    return self.handoff.sourceOwnerReleaseObserved;
}

- (NSDictionary<NSString *,id> *)diagnosticSnapshot {
    UIView *presentationView = self.handoff.presentationLease.presentationView;
    MFSceneSurfaceContainerView *surfaceContainer =
        [self.hostView isKindOfClass:MFSceneSurfaceContainerView.class] ?
            (MFSceneSurfaceContainerView *)self.hostView : nil;
    NSUInteger layerCount = MFHandoffSessionLayerCount(
        presentationView.layer);
    BOOL presenterReady = self.phase == MFHostedSceneSessionPhaseReady &&
        self.handoff.presentationLease.active &&
        self.handoff.executionLease.active && presentationView != nil &&
        surfaceContainer.orientationNormalizationSupported;
    return @{
        @"sessionIdentifier": self.sessionIdentifier ?: @"",
        @"bundleIdentifier": self.bundleIdentifier ?: @"",
        @"phase": @(self.phase),
        @"sceneIdentifier": self.sceneIdentifierValue ?: @"",
        @"sceneToken": MFHandoffSessionToken(self.scene),
        @"handleToken": MFHandoffSessionToken(self.sceneHandle),
        @"clientProcessToken": MFHandoffSessionToken(self.clientProcess),
        @"applicationToken": MFHandoffSessionToken(self.application),
        @"scenePresenterClass": self.scenePresenterObject == nil ? @"" :
            NSStringFromClass([self.scenePresenterObject class]),
        @"hostClass": self.hostView == nil ? @"" :
            NSStringFromClass(self.hostView.class),
        @"hostBounds": self.hostView == nil ? @"" :
            NSStringFromCGRect(self.hostView.bounds),
        @"hostDetails": @{
            @"route": @"scene-surface-handoff-v163",
            @"directNativeSceneViewHost": @NO,
            @"sceneSurfaceContainerView": @YES,
            @"remoteSurfaceRevealAllowed": @YES,
            @"shellMutatesNativePresentationTransform": @NO,
            @"orientationNormalizationSupported": @(
                surfaceContainer.orientationNormalizationSupported),
            @"orientationNormalizationApplied": @(
                surfaceContainer.orientationNormalizationApplied),
            @"presentationTransform": NSStringFromCGAffineTransform(
                surfaceContainer.presentationTransform),
            @"orientationNormalizationTransform":
                NSStringFromCGAffineTransform(
                    surfaceContainer.orientationNormalizationTransform),
            @"makeBeforeBreak": @YES,
            @"legacyPresenterFallbackUsed": @NO,
            @"keepAliveSystemBackground":
                self.backgroundTransitionDetails ?: @{}
        },
        @"presentationReadiness": @{
            @"ready": @(presenterReady && layerCount > 0),
            @"presenterReady": @(presenterReady),
            @"layerCount": @(layerCount),
            @"sceneSurfaceHandoff": @YES,
            @"nativePresentationBounds": presentationView == nil ? @"" :
                NSStringFromCGRect(presentationView.bounds)
        },
        @"handoff": [self.handoff diagnosticSnapshot] ?: @{},
        @"runtimeContracts": @{
            @"implementation": @"transition-handoff-v163",
            @"exactSceneIdentity": @YES,
            @"presentationLease": @YES,
            @"executionLease": @YES,
            @"surfaceContainer": @YES,
            @"fallback": @"none"
        }
    };
}

- (void)preserveApplicationTaskWithCompletion:
        (MFHostedSceneSessionCloseCompletion)completion {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self preserveApplicationTaskWithCompletion:completion];
        });
        return;
    }
    if (self.phase != MFHostedSceneSessionPhaseReady ||
        self.scene == nil || self.sceneHandle == nil ||
        self.clientProcess == nil || self.handoff == nil ||
        self.handoff.closed) {
        if (completion != nil) {
            completion([NSError errorWithDomain:
                @"com.xcode.meiflow.scene-surface-handoff-session"
                code:1
                userInfo:@{NSLocalizedDescriptionKey:
                    @"The Handoff Session is not ready for a keep-alive close."}]);
        }
        return;
    }
    id scene = self.scene;
    id sceneHandle = self.sceneHandle;
    id clientProcess = self.clientProcess;
    self.phase = MFHostedSceneSessionPhaseClosing;
    self.preservationResult = nil;
    [self.hostView removeFromSuperview];
    [self.handoff closeWithReason:@"keepalive-close-v166"
                      completion:^(NSError *handoffError) {
        if (handoffError != nil) {
            self.phase = MFHostedSceneSessionPhaseFailed;
            if (completion != nil) completion(handoffError);
            return;
        }
        [[MFSceneOwnerHandoffController sharedController] forgetClosedHandoff:self.handoff];
        self.hostView = nil;
        MFSceneSystemBackgroundTransitionPerform(
            scene,
            sceneHandle,
            clientProcess,
            1.5,
            ^(NSDictionary<NSString *, id> *details,
              NSError *backgroundError) {
                BOOL backgroundVerified = backgroundError == nil &&
                    [details[@"systemBackgroundReadback"] boolValue] &&
                    [details[@"systemLifecycleReadback"] boolValue] &&
                    [details[@"exactIdentityPreserved"] boolValue];
                self.preservationResult = [MFScenePreservationResult resultWithDisposition:
                    (backgroundVerified ? MFScenePreservationDispositionBackgrounded : MFScenePreservationDispositionFailed)
                    scene:scene handle:sceneHandle clientProcess:clientProcess];
                self.backgroundTransitionDetails = details ?: @{};
                self.phase = backgroundError == nil ?
                    MFHostedSceneSessionPhaseBackgrounded :
                    MFHostedSceneSessionPhaseFailed;
                NSLog(@"[MeiFlow] small-window handoff-close stage=%@ bundle=%@ route=%@ attempt=%@ elapsed=%@ exactIdentity=%d systemBackground=%d systemLifecycle=%d verificationPerformed=%d settingsRouteAccepted=%d error=%@",
                      backgroundError == nil ?
                          @"background-committed-v167" :
                          @"background-rejected-v167",
                      self.bundleIdentifier ?: @"",
                      details[@"route"] ?: @"",
                      details[@"verificationAttempt"] ?: @0,
                      details[@"verificationElapsedSeconds"] ?: @0,
                      [details[@"exactIdentityPreserved"] boolValue],
                      [details[@"systemBackgroundReadback"] boolValue],
                      [details[@"systemLifecycleReadback"] boolValue],
                  [details[@"boundedCompletionVerificationUsed"] boolValue],
                  [details[@"settingsRouteAccepted"] boolValue],
                      backgroundError.localizedDescription ?: @"");
                if (completion != nil) completion(backgroundError);
            });
    }];
}

// B26 (442): the keep-alive close above commits the Scene to system
// background by contract (the window closes, the App task survives). A
// presenter swap in a landed window must not: the App would get a
// background/foreground cycle under the frozen snapshot, and a running camera
// view stays frozen afterwards (device, WeChat scan after Mini -> lightweight).
- (void)releasePresenterForReplacementWithCompletion:
        (MFHostedSceneSessionCloseCompletion)completion {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self releasePresenterForReplacementWithCompletion:completion];
        });
        return;
    }
    if (self.phase != MFHostedSceneSessionPhaseReady ||
        self.scene == nil || self.sceneHandle == nil ||
        self.clientProcess == nil || self.handoff == nil ||
        self.handoff.closed) {
        if (completion != nil) {
            completion([NSError errorWithDomain:
                @"com.xcode.meiflow.scene-surface-handoff-session"
                code:3
                userInfo:@{NSLocalizedDescriptionKey:
                    @"The Handoff Session is not ready for a presenter replacement."}]);
        }
        return;
    }
    self.phase = MFHostedSceneSessionPhaseClosing;
    self.preservationResult = nil;
    // 446: the host stays in the shell until replaceHostView: swaps it for the
    // new presenter's host in one transaction (no blank frame, no hidden host).
    [self.handoff closeWithReason:@"presenter-replacement-v442"
                      completion:^(NSError *handoffError) {
        if (handoffError != nil) {
            self.phase = MFHostedSceneSessionPhaseFailed;
            if (completion != nil) completion(handoffError);
            return;
        }
        [[MFSceneOwnerHandoffController sharedController] forgetClosedHandoff:self.handoff];
        self.hostView = nil;
        self.phase = MFHostedSceneSessionPhaseClosed;
        NSLog(@"[MeiFlow] small-window handoff-close stage=presenter-released-for-replacement-v442 bundle=%@ systemBackground=0 sceneForegroundPreserved=1",
              self.bundleIdentifier ?: @"");
        if (completion != nil) completion(nil);
    }];
}

- (void)relinquishFloatingPresenterAfterWorkspaceCommitWithCompletion:
        (MFHostedSceneSessionCloseCompletion)completion {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self relinquishFloatingPresenterAfterWorkspaceCommitWithCompletion:completion];
        });
        return;
    }
    if (self.phase == MFHostedSceneSessionPhaseClosed ||
        (self.phase == MFHostedSceneSessionPhaseBackgrounded && self.handoff.closed)) {
        if (completion != nil) completion(nil);
        return;
    }
    if (self.phase == MFHostedSceneSessionPhaseClosing) {
        if (completion != nil) completion([NSError errorWithDomain:
            @"com.xcode.meiflow.scene-surface-handoff-session" code:2
            userInfo:@{NSLocalizedDescriptionKey:@"The floating handoff is already closing."}]);
        return;
    }
    self.phase = MFHostedSceneSessionPhaseClosing;
    [self.hostView removeFromSuperview];
    [self.handoff closeWithReason:@"workspace-committed-floating-release"
                      completion:^(NSError *error) {
        self.hostView = nil;
        // Same contract as every provider: the floating presenter is gone and
        // the exact task is retained by Workspace (WorkspaceFull keep-alive).
        self.phase = error == nil ? MFHostedSceneSessionPhaseBackgrounded : MFHostedSceneSessionPhaseFailed;
        if (error == nil) [[MFSceneOwnerHandoffController sharedController] forgetClosedHandoff:self.handoff];
        // Workspace owns these native objects now. Retain their identity for
        // the next role request; never background or destroy the adopted Scene.
        NSLog(@"[MeiFlow] small-window handoff stage=workspace-floating-released-v298 bundle=%@ scene=%@ exactIdentityRetained=%d hostDetached=1 handoffClosed=%d executionActive=%d presentationActive=%d sceneBackgroundInvoked=0 error=%@",
            self.bundleIdentifier, self.sceneIdentifierValue,
            self.scene != nil && self.sceneHandle != nil && self.clientProcess != nil,
            self.handoff.closed, self.handoff.executionLease.active,
            self.handoff.presentationLease.active, error.localizedDescription ?: @"");
        if (completion != nil) completion(error);
    }];
}

- (void)closeWithCompletion:(MFHostedSceneSessionCloseCompletion)completion {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self closeWithCompletion:completion];
        });
        return;
    }
    if (self.phase == MFHostedSceneSessionPhaseClosed) {
        if (completion != nil) completion(nil);
        return;
    }
    if (self.phase == MFHostedSceneSessionPhaseClosing) {
        if (completion != nil) {
            completion([NSError errorWithDomain:
                @"com.xcode.meiflow.scene-surface-handoff-session"
                code:1
                userInfo:@{NSLocalizedDescriptionKey:
                    @"The handoff session is already closing."}]);
        }
        return;
    }
    self.phase = MFHostedSceneSessionPhaseClosing;
    [self.hostView removeFromSuperview];
    [self.handoff closeWithReason:@"hosted-session-close-v163"
                      completion:^(NSError *error) {
        if (error == nil) [[MFSceneOwnerHandoffController sharedController] forgetClosedHandoff:self.handoff];
        self.hostView = nil;
        self.scene = nil;
        self.sceneHandle = nil;
        self.clientProcess = nil;
        self.application = nil;
        self.handoff = nil;
        self.phase = error == nil ? MFHostedSceneSessionPhaseClosed :
            MFHostedSceneSessionPhaseFailed;
        if (completion != nil) completion(error);
    }];
}

@end
