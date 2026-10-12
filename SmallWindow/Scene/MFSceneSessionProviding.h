#import <Foundation/Foundation.h>

#import "MFHostedSceneSession.h"

@class MFSmallWindowRequest;

NS_ASSUME_NONNULL_BEGIN

typedef void (^MFSceneSessionPreparationCompletion)(
    id<MFHostedSceneSession> _Nullable session,
    NSError * _Nullable error
);

// A system-provided launch view can be displayed before a process/Scene
// exists. Acceptance grants visual staging only, never session/input ownership.
typedef BOOL (^MFSceneStartupPresentationHandler)(UIView *view);

@protocol MFSceneSessionProviding <NSObject>

- (void)prepareSessionForRequest:(MFSmallWindowRequest *)request
                       completion:(MFSceneSessionPreparationCompletion)completion;

@optional
- (void)setStartupPresentationHandler:(nullable MFSceneStartupPresentationHandler)handler;
// Fullscreen handoff only: this is a real inactive native presentation, not a
// launch placeholder. Returning YES means mounted, not visible or interactive.
- (void)setPreparedPresentationHandler:(nullable MFSceneStartupPresentationHandler)handler;
// Providers that issue a native resume keep cancellation serialized until
// their bounded cleanup finishes; this does not revoke an issued transaction.
- (void)cancelPreparationWithCompletion:(MFHostedSceneSessionCloseCompletion)completion;

@end

NS_ASSUME_NONNULL_END
