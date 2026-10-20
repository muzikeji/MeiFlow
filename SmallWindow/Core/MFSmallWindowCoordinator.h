#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#import "MFHostedSceneSession.h"
#import "MFSceneSessionProviding.h"
#import "MFSmallWindowPresenting.h"
#import "MFSmallWindowRequest.h"
#import "MFSmallWindowState.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSErrorDomain const MFSmallWindowErrorDomain;

typedef NS_ERROR_ENUM(MFSmallWindowErrorDomain, MFSmallWindowErrorCode) {
    MFSmallWindowErrorInvalidRequest = 1,
    MFSmallWindowErrorBusy,
    MFSmallWindowErrorScenePreparationFailed,
    MFSmallWindowErrorHostViewUnavailable,
    MFSmallWindowErrorPresentationFailed,
    MFSmallWindowErrorCancelled,
    MFSmallWindowErrorInvalidStateTransition
};

typedef void (^MFSmallWindowOpenCompletion)(UIView * _Nullable hostView,
                                            NSError * _Nullable error);
typedef void (^MFSmallWindowCloseCompletion)(NSError * _Nullable error);
typedef void (^MFSmallWindowSurfaceRebindCompletion)(NSError * _Nullable error);

@interface MFSmallWindowCoordinator : NSObject

@property (nonatomic, assign, readonly) MFSmallWindowState state;
@property (nonatomic, strong, readonly, nullable) MFSmallWindowRequest *activeRequest;
@property (nonatomic, strong, readonly, nullable) UIView *hostView;
@property (nonatomic, strong, readonly, nullable) id<MFHostedSceneSession> activeSession;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithSessionProvider:(id<MFSceneSessionProviding>)sessionProvider
                         presenter:(id<MFSmallWindowPresenting>)presenter
    NS_DESIGNATED_INITIALIZER;

- (void)openRequest:(MFSmallWindowRequest *)request
          completion:(MFSmallWindowOpenCompletion)completion;
- (BOOL)minimizeWithError:(NSError **)error;
- (BOOL)restoreLightweightWithError:(NSError **)error;
- (BOOL)restoreMinimizedWithError:(NSError **)error;
- (BOOL)hideAtEdgeWithError:(NSError **)error;
- (void)rebindActiveSurfaceWithCompletion:
    (MFSmallWindowSurfaceRebindCompletion)completion;
/// Replaces the active session's presenter with one prepared by `provider` for
/// the same Scene, handle and client process (object identity), keeping the App
/// task alive across the swap. A fullscreen hand-over uses it to move from the
/// single-layer presenter to the standard whole-Scene presenter.
// Swaps the active session's presenter in place for the same exact Scene. The
// Scene stays foreground throughout when the session offers
// releasePresenterForReplacementWithCompletion: (442, B26).
- (void)replaceActiveSessionUsingProvider:(id<MFSceneSessionProviding>)provider
                               completion:(MFSmallWindowSurfaceRebindCompletion)completion;
- (void)refreshOpeningNativeOrientationSurfaceWithCompletion:
    (MFSmallWindowSurfaceRebindCompletion)completion;
- (void)closeWithCompletion:(nullable MFSmallWindowCloseCompletion)completion;
- (void)closePreservingApplicationTaskWithCompletion:
    (void (^)(id<MFHostedSceneSession> _Nullable preservedSession,
              NSError * _Nullable error))completion;
- (void)closeAfterWorkspaceCommitWithCompletion:
    (void (^)(id<MFHostedSceneSession> _Nullable preservedSession,
              NSError * _Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
