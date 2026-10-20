#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "MFScenePreservationResult.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFHostedSceneSessionPhase) {
    MFHostedSceneSessionPhasePreparing = 0,
    MFHostedSceneSessionPhaseActivating,
    MFHostedSceneSessionPhaseWaitingForSurface,
    MFHostedSceneSessionPhaseReady,
    MFHostedSceneSessionPhaseClosing,
    MFHostedSceneSessionPhaseClosed,
    MFHostedSceneSessionPhaseFailed,
    MFHostedSceneSessionPhaseBackgrounded
};

typedef void (^MFHostedSceneSessionCloseCompletion)(NSError * _Nullable error);
typedef void (^MFHostedSceneSessionPresentationRefreshCompletion)(
    UIView * _Nullable hostView,
    NSError * _Nullable error
);

@protocol MFHostedSceneSession <NSObject>

@property (nonatomic, copy, readonly) NSString *sessionIdentifier;
@property (nonatomic, copy, readonly) NSString *bundleIdentifier;
@property (nonatomic, assign, readonly) MFHostedSceneSessionPhase phase;
@property (nonatomic, strong, readonly) UIView *hostView;

// A property-list-safe snapshot of the private Scene lifecycle contract used
// by the concrete adapter. Functional tests persist this instead of relying on
// unified logging, which is not consistently available on RootHide devices.
@optional
@property (nonatomic, strong, readonly, nullable) MFScenePreservationResult *preservationResult;
@property (nonatomic, copy, readonly) NSDictionary<NSString *, id> *diagnosticSnapshot;
@property (nonatomic, strong, readonly) id sceneObject;
@property (nonatomic, strong, readonly) id sceneHandleObject;
@property (nonatomic, strong, readonly) id sceneEntityObject;
// The active _UIScenePresenter is a separate system owner from FBScene.
// Snapshot context/snapshot messages belong to this object, so task
// persistence must never infer it from sceneObject.
@property (nonatomic, strong, readonly) id scenePresenterObject;
// Cross-orientation sessions are owned by the system Scene view controller,
// not by a standalone SceneView or a synthetic _UIScenePresenter.  Exposing
// the retained owner lets the shell verify that distinction without treating
// the controller as a presenter.
@property (nonatomic, strong, readonly) id sceneViewControllerObject;
@property (nonatomic, strong, readonly) UIView
    *sceneViewControllerRootViewObject;
@property (nonatomic, strong, readonly) UIView *nativeContentViewObject;
@property (nonatomic, strong, readonly) id applicationObject;
@property (nonatomic, copy, readonly) NSString *sceneIdentifierValue;
// Make-before-break sessions publish the exact source-owner release observed
// by the prioritized-presenter setter. Generic Scene foreground/background
// state is not a substitute while TaskBridge intentionally protects Scene
// execution.
@property (nonatomic, assign, readonly) BOOL sourceOwnerReleaseObserved;

// Commits the exact system Scene to running-background, closes only the
// floating presentation lease, and retains the App/process/Scene/handle owner
// chain. Success means the system settings read back foreground=NO and
// backgrounded=YES; callers must not add a recurring owner poll afterward.
- (void)preserveApplicationTaskWithCompletion:
    (MFHostedSceneSessionCloseCompletion)completion;

// A landed window swaps its floating presenter in place (hand-over
// single-layer presenter -> whole-Scene presenter). Only the floating
// presentation and execution leases end; the exact Scene stays foreground, so
// the App sees no background/foreground cycle under the frozen snapshot (B26,
// 442). Scene, handle and process stay readable for the identity check.
- (void)releasePresenterForReplacementWithCompletion:
    (MFHostedSceneSessionCloseCompletion)completion;
// Workspace has already adopted this exact Scene. This is an irreversible,
// best-effort release of only MeiFlow's floating presenter: the App, process,
// Scene and handle remain retained and no failure may reactivate the presenter.
- (void)relinquishFloatingPresenterAfterWorkspaceCommitWithCompletion:
    (MFHostedSceneSessionCloseCompletion)completion;

// Opening-only native-orientation repair. The shell is still hidden and the
// SurfaceLease is not committed. This refreshes only the floating presenter
// for the exact same Scene/handle/process; it does not write Scene foreground
// or backgrounded settings and does not create another App Scene.
- (void)refreshOpeningPresentationWithCompletion:
    (MFHostedSceneSessionPresentationRefreshCompletion)completion;

@required

// A provider returns only after the system-owned presenter is active and its
// presentation view is ready. Closing tears down that presenter symmetrically.
- (void)closeWithCompletion:(MFHostedSceneSessionCloseCompletion)completion;

@end

NS_ASSUME_NONNULL_END
