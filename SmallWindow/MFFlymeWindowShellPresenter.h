#import <Foundation/Foundation.h>

#import "MFSmallWindowPresenting.h"

NS_ASSUME_NONNULL_BEGIN

@protocol MFHostedSceneSession;

typedef void (^MFFlymeInteractionEventHandler)(
    NSString *event,
    NSDictionary<NSString *, id> *details
);

typedef NS_ENUM(NSUInteger, MFFlymeWindowPresentationMode) {
    MFFlymeWindowPresentationModeDetached = 0,
    MFFlymeWindowPresentationModeStaged,
    MFFlymeWindowPresentationModeLightweight,
    MFFlymeWindowPresentationModeMini,
    MFFlymeWindowPresentationModeEdgeHidden,
    MFFlymeWindowPresentationModeTransition,
    MFFlymeWindowPresentationModeFrozenHandoff
};

typedef NS_ENUM(NSUInteger, MFFlymeWindowInputContract) {
    MFFlymeWindowInputContractNone = 0,
    MFFlymeWindowInputContractLightweightClientAndShell,
    // Kept at the existing enum value for the Service/reporting ABI. The
    // executable contract is now the single system-global Mini recognizer,
    // never a local UIKit shield.
    MFFlymeWindowInputContractMiniShield,
    MFFlymeWindowInputContractEdgeCapsule,
    MFFlymeWindowInputContractTransitionShield,
    MFFlymeWindowInputContractPassThrough
};

@interface MFFlymeWindowShellPresenter : NSObject <MFSmallWindowPresenting>

@property (nonatomic, copy, nullable) dispatch_block_t minimizeRequestHandler;
@property (nonatomic, copy, nullable) dispatch_block_t restoreRequestHandler;
@property (nonatomic, copy, nullable) dispatch_block_t restoreMinimizedRequestHandler;
@property (nonatomic, copy, nullable) dispatch_block_t hideAtEdgeRequestHandler;
@property (nonatomic, copy, nullable) dispatch_block_t fullscreenRequestHandler;
@property (nonatomic, copy, nullable) dispatch_block_t closeRequestHandler;
@property (nonatomic, copy, nullable) MFFlymeInteractionEventHandler
    interactionEventHandler;
@property (nonatomic, assign) BOOL defersInitialRevealUntilClientLayer;
@property (nonatomic, assign, readonly) MFFlymeWindowPresentationMode
    presentationMode;
@property (nonatomic, assign, readonly) MFFlymeWindowInputContract
    inputContract;
@property (nonatomic, assign, readonly) BOOL inputContractSatisfied;
@property (nonatomic, assign, readonly) BOOL hostRevealed;

- (BOOL)revealClientLayerForRequest:(MFSmallWindowRequest *)request
                              error:(NSError **)error;
- (BOOL)restoreLightweightHostViewForRequest:(MFSmallWindowRequest *)request
                                       error:(NSError **)error;
// Used by an atomic main/Mini role swap. The next minimize consumes this side
// exactly once, so the former main window inherits the mounted slot's corner.
- (void)setNextMiniAnchorOnLeft:(BOOL)onLeft;
- (void)clearPendingMiniAnchorOverride;
- (BOOL)isMiniAnchoredLeft;
- (void)reconcileInteractionOwnership;
// Synchronously withdraws this Presenter's exact Mini generation. External
// Workspace takeover calls this before detaching the visual shell.
- (void)relinquishMiniSystemInputOwnership;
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

- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
