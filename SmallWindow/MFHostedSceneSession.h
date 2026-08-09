#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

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
typedef void (^MFHostedSceneSessionRebindCompletion)(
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
@property (nonatomic, copy, readonly) NSDictionary<NSString *, id> *diagnosticSnapshot;
@property (nonatomic, strong, readonly) id sceneObject;
@property (nonatomic, strong, readonly) id sceneHandleObject;
@property (nonatomic, strong, readonly) id sceneEntityObject;
// The active _UIScenePresenter is a separate system owner from FBScene.
// TrollOpen's suspend-snapshot chain sends newSnapshotContext/newSnapshot to
// this object, so task persistence must never infer it from sceneObject.
@property (nonatomic, strong, readonly) id scenePresenterObject;
@property (nonatomic, strong, readonly) id applicationObject;
@property (nonatomic, copy, readonly) NSString *sceneIdentifierValue;

// Rebuilds only the system presentation lease for the same Scene. The App,
// process, Scene identity and owner handle remain unchanged.
- (void)rebindPresentationWithCompletion:
    (MFHostedSceneSessionRebindCompletion)completion;

// Closes only the floating presentation lease while retaining the App,
// process, Scene and handle owner chain as a normal background task.
- (void)preserveApplicationTaskWithCompletion:
    (MFHostedSceneSessionCloseCompletion)completion;

// Workspace has already adopted this exact Scene. This is an irreversible,
// best-effort release of only MeiFlow's floating presenter: the App, process,
// Scene and handle remain retained and no failure may reactivate the presenter.
- (void)relinquishFloatingPresenterAfterWorkspaceCommitWithCompletion:
    (MFHostedSceneSessionCloseCompletion)completion;

@required

// A provider returns only after the system-owned presenter is active and its
// presentation view is ready. Closing tears down that presenter symmetrically.
- (void)closeWithCompletion:(MFHostedSceneSessionCloseCompletion)completion;

@end

NS_ASSUME_NONNULL_END
