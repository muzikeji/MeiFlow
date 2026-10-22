#import <Foundation/Foundation.h>

#import "MFSmallWindowPresenting.h"
#import "QuickReply/SpringBoard/MFQuickSessionDockHosting.h"
#import "../Geometry/MFSmallWindowShellInputContractPolicy.h"

NS_ASSUME_NONNULL_BEGIN

@protocol MFHostedSceneSession;
@class MFQuickSessionDockSnapshot;

typedef void (^MFSmallWindowInteractionEventHandler)(
    NSString *event,
    NSDictionary<NSString *, id> *details
);

@class MFSmallWindowInteractiveShrink;
@interface MFSmallWindowShellPresenter : NSObject
    <MFSmallWindowPresenting, MFQuickSessionDockHosting>

@property (nonatomic, strong, nullable) MFSmallWindowInteractiveShrink *interactiveShrink;
- (BOOL)beginInteractiveShrinkPreview;
- (BOOL)beginInteractiveShrinkPreviewForSession:(id<MFHostedSceneSession>)session;
@property (nonatomic, assign, readonly) BOOL liveDismissalStarted;
- (void)animateLiveDismissalWithCompletion:(dispatch_block_t)completion;
@property (nonatomic, copy, nullable) dispatch_block_t minimizeRequestHandler;
@property (nonatomic, copy, nullable) dispatch_block_t yieldToWorkspaceRequestHandler;
// System input/exclusion frames use the physical UIScreen coordinate space.
@property (nonatomic, copy, nullable) NSArray<NSValue *> * (^globalInputExclusionRectsProvider)(void);
- (NSArray<NSValue *> *)globalManagementInputRects;
- (BOOL)hasPresentedInteraction;
+ (void)announceNotificationWindowFailure;
- (void)presentNotificationConversationFailure;
- (void)clearNotificationFailureMessage;

@property (nonatomic, copy, nullable) dispatch_block_t restoreRequestHandler;
@property (nonatomic, copy, nullable) dispatch_block_t restoreMinimizedRequestHandler;
@property (nonatomic, copy, nullable) dispatch_block_t hideAtEdgeRequestHandler;
@property (nonatomic, copy, nullable) dispatch_block_t fullscreenRequestHandler;
@property (nonatomic, copy, nullable) dispatch_block_t closeRequestHandler;
// Called (asynchronously on main) when a display change takes this shell
// out of the landscape workspace, before the front display reports where the
// user went; the worker decides whether the landscape host was left (453).
@property (nonatomic, copy, nullable) void (^landscapeWorkspaceExitHandler)(NSString *reason);
@property (nonatomic, copy, nullable) dispatch_block_t
    keyboardDismissRequestHandler;
@property (nonatomic, copy, nullable) MFSmallWindowInteractionEventHandler
    interactionEventHandler;
@property (nonatomic, assign) BOOL defersInitialRevealUntilClientLayer;
// The direct cold route fades in the one native surface at its final bounds;
// it does not scale an estimated launch card into the live shell.
@property (nonatomic, assign) BOOL initialRevealPreservesGeometry;
// A user-expanded App selector temporarily owns the landscape accessory rail.
@property (nonatomic, assign) BOOL launcherAppSelectionExpanded;
@property (nonatomic, assign, readonly) MFSmallWindowShellPresentationMode
    presentationMode;
@property (nonatomic, assign, readonly) MFSmallWindowShellInputContract
    inputContract;
@property (nonatomic, assign, readonly) BOOL inputContractSatisfied;
@property (nonatomic, assign, readonly) BOOL hostRevealed;
// Orthogonal to presentationMode: AppSwitcher temporarily suppresses only the
// final window's pixels and input delivery. The hosted Scene, role, geometry,
// Mini owner, and transition generation remain unchanged.
@property (nonatomic, assign, readonly) BOOL systemSwitcherVisuallyOccluded;
// The Dock is a sibling accessory in this Presenter's existing transparent
// overlay window. Platform routing and acknowledgement remain outside the
// Presenter; these callbacks carry opaque process-local handles only.
@property (nonatomic, copy, nullable) BOOL
    (^quickSessionSelectionRequestHandler)(NSString *opaqueSessionHandle);
@property (nonatomic, copy, nullable) BOOL
    (^quickSessionPinRequestHandler)(NSString *opaqueSessionHandle);
// Emitted only after the Presenter-owned confirmation alert is accepted.
@property (nonatomic, copy, nullable) void
    (^quickSessionBlacklistRequestHandler)(NSString *opaqueSessionHandle);
@property (nonatomic, copy, nullable) void
    (^quickSessionDockVisibilityHandler)(BOOL visible);
// presentationMode has no in-flight value during asynchronous role changes.
// The owning Coordinator must drive this orthogonal input for the entire
// transition interval so the Dock cannot flash in an unstable geometry.
@property (nonatomic, assign, getter=isQuickSessionDockTransitionActive)
    BOOL quickSessionDockTransitionActive;
@property (nonatomic, assign, readonly) BOOL landscapeWorkspaceActive;
// YES once this attachment has been laid out in the landscape workspace, and
// still YES after a display change moved it out (the home screen is
// portrait, so the live flag is already NO when the front display reports
// the home screen). Reset when the host view is detached (452).
@property (nonatomic, assign, readonly) BOOL landscapeWorkspaceEverActive;
@property (nonatomic, assign, readonly) BOOL liveFullscreenPresentation;
// Visual-only yield; the Scene and execution protection remain retained.
- (BOOL)yieldEmptyFullscreenCanvasToNativeTarget;
// Before Workspace adopts the Scene: a still of the fullscreen card covers the
// screen until SpringBoard has drawn (MFFullscreenHandoffCurtain).
- (BOOL)raiseFullscreenHandoffCurtain;
// `coversStatusBar`: the App hides its status bar (the curtain then covers
// SpringBoard's, which would otherwise linger over the App's first frames).
- (BOOL)raiseFullscreenHandoffCurtainCoveringStatusBar:(BOOL)coversStatusBar;
- (void)observeFullscreenVisualTransferUntil:(NSTimeInterval)uptimeDeadline evaluate:(BOOL (^)(void))evaluate;
@property (nonatomic, assign, readonly) BOOL fullscreenVisualReady;
- (BOOL)animateLiveContentToFullscreenWithCompletion:(nullable dispatch_block_t)completion;
- (void)restoreLiveLightweightAfterFullscreenFailureWithCompletion:(nullable dispatch_block_t)completion;


- (void)applyQuickSessionDockSnapshot:
            (nullable MFQuickSessionDockSnapshot *)snapshot
                               animated:(BOOL)animated;
// Re-evaluates only the shell's physical display workspace from the current
// exact system orientation and UIScreen coordinate space.  This is idempotent
// and never recreates, detaches, or requests geometry for the hosted Scene.
- (void)reconcileDisplayWorkspaceForReason:(NSString *)reason;
// Executable, property-list-safe proof that the mounted shell has converged to
// the current display workspace. Surface/input readiness alone cannot prove
// that a cross-aspect card is presented with the final physical geometry.
- (NSDictionary<NSString *, id> *)displayWorkspaceContractDiagnosticSnapshot;

// Bootstrap may attach a live native host while the target temporarily owns
// the system Workspace. Once Home/source release and a stable display basis
// are proven, this prepares the final card while the shell is still invisible.
// It never authorizes reveal, creates a Scene, or rotates client pixels.
- (BOOL)prepareHiddenBootstrapDisplayWorkspaceForRequest:
            (MFSmallWindowRequest *)request
                                  expectedDisplayLandscape:
            (BOOL)expectedDisplayLandscape
                                             diagnostics:
            (NSDictionary<NSString *, id> * _Nullable * _Nullable)diagnostics
                                                   error:(NSError **)error;

- (BOOL)revealClientLayerForRequest:(MFSmallWindowRequest *)request
                              error:(NSError **)error;
@property (nonatomic, readonly) BOOL hasNativeStartupView;
@property (nonatomic, assign) BOOL nativeStartupStartsMinimized;
@property (nonatomic, assign) BOOL nativeStartupMiniOnLeft;

// Router-owned, synchronous role exchange. Visual pose updates must not
// overwrite another participant's process-wide input target mid-transaction.
- (void)beginRoleInputTransition;
- (void)endRoleInputTransition;
// Rebuilds only the still-hidden shell geometry from the system presenter's
// current native host bounds. This never rotates the hosted content and is
// rejected after reveal or while another presentation role owns the shell.
- (BOOL)reconcileStagedHostGeometryForRequest:
            (MFSmallWindowRequest *)request
                                  diagnostics:
            (NSDictionary<NSString *, id> * _Nullable * _Nullable)diagnostics
                                        error:(NSError **)error;
- (BOOL)restoreLightweightHostViewForRequest:(MFSmallWindowRequest *)request
                                       error:(NSError **)error;
// Used by an atomic main/Mini role swap. The next minimize consumes this side
// exactly once, so the former main window inherits the mounted slot's corner.
- (void)setNextMiniAnchorOnLeft:(BOOL)onLeft;
// Rollback-only one-shot. The next Lightweight -> Mini transition restores
// the previously mounted Mini's vertical center instead of using the fresh
// landscape top-entry policy.
- (void)setNextMiniEntryRestoresExistingCenter;
- (void)clearPendingMiniAnchorOverride;
- (BOOL)isMiniAnchoredLeft;
- (void)reconcileInteractionOwnership;
- (void)queueContentLayout:(NSDictionary *)layout;
// Property-list-safe decomposition of the executable input gate. The public
// boolean above is derived from this exact snapshot so diagnostics cannot drift
// from production admission behavior.
- (NSDictionary<NSString *, id> *)inputContractDiagnosticSnapshot;
// Synchronously withdraws this Presenter's exact Mini generation. External
// Workspace takeover calls this before detaching the visual shell.
- (void)relinquishMiniSystemInputOwnership;
- (void)setSystemSwitcherVisuallyOccluded:(BOOL)occluded
                                   reason:(NSString *)reason;
- (BOOL)captureClientSnapshotWithReason:(NSString *)reason
                                  error:(NSError **)error;
- (BOOL)freezeClientSurfaceWithReason:(NSString *)reason
                                error:(NSError **)error;
- (BOOL)resumeClientSurfaceWithReason:(NSString *)reason
                                error:(NSError **)error;
- (BOOL)bringPresentationToFrontWithError:(NSError **)error;

// Verifies only object identity and UIKit/QuartzCore attachment using the
// already-created Scene session.  The snapshot is property-list safe and
// deliberately distinguishes structural attachment from proof that the
// system still prioritizes this presenter.
- (NSDictionary<NSString *, id> *)surfaceBindingSnapshotForSession:
    (nullable id<MFHostedSceneSession>)session;

// Returns YES only when the expected presenter still returns the exact host
// mounted in this shell and a live client surface is present.  The snapshot
// reports prioritized-presenter evidence separately; callers must combine it
// with Workspace route/front-display observations when that private evidence
// is unavailable.
- (BOOL)hasLiveSurfaceBindingForSession:
            (nullable id<MFHostedSceneSession>)session
                              diagnostics:
            (NSDictionary<NSString *, id> * _Nullable * _Nullable)diagnostics;
// Lock recovery keeps the replacement host hidden behind an in-memory last
// frame until it is ready. This verifies exact structural identity and live
// client descendants without requiring the intentionally hidden host layer.
- (BOOL)hasRecoverableFrozenSurfaceBindingForSession:
            (nullable id<MFHostedSceneSession>)session
                              diagnostics:
            (NSDictionary<NSString *, id> * _Nullable * _Nullable)diagnostics;

- (NSDictionary<NSString *, id> *)diagnosticSnapshot;
// Geometry/visibility facts only, never a claim that the native target displayed a frame.
- (NSDictionary<NSString *, id> *)presentationContinuitySnapshot;

@end

NS_ASSUME_NONNULL_END
