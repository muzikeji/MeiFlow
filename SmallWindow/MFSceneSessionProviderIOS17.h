#import <Foundation/Foundation.h>

#import "MFSceneSessionProviding.h"

NS_ASSUME_NONNULL_BEGIN

// Bundle-driven iOS 17 system-owner adapter. Owner objects are retained in a
// bounded per-bundle lifecycle store. Existing system Scenes remain authoritative;
// the adapter does not create a second Scene or directly activate FBScene.
@interface MFSceneSessionProviderIOS17 : NSObject <MFSceneSessionProviding>

// Resumes only the caller's already-resolved system Scene identity. This path
// revalidates the unique external handle, Scene and client process, reconstructs
// the verified owner record only when it resolves back to those exact objects,
// and foregrounds that same running Scene with FBUpdateSceneTransaction before
// creating the floating _UIScenePresenter. It never launches a process, creates
// a second Scene, or falls back to a bundle-only Workspace open.
- (void)prepareExactExistingSessionForRequest:(MFSmallWindowRequest *)request
                                expectedScene:(id)expectedScene
                               expectedHandle:(id)expectedHandle
                        expectedClientProcess:(id)expectedClientProcess
                                   completion:
    (MFSceneSessionPreparationCompletion)completion;

@end

NS_ASSUME_NONNULL_END
