#import <Foundation/Foundation.h>

#import "MFSceneSessionProviding.h"

NS_ASSUME_NONNULL_BEGIN

// iOS 17 system-Scene acquisition boundary. DirectSystemScene opens use this
// provider to obtain or reuse a real Scene without first making the target App
// the full-screen Workspace input owner. Exact current-owner handoff uses the
// separate MFSceneSurfaceHandoffSessionProvider. Both results must still pass
// HostedSession and native Surface readiness validation.
@interface MFIOS17SceneSessionProvider : NSObject <MFSceneSessionProviding>

- (instancetype)initForNativeColdStart;

@end

NS_ASSUME_NONNULL_END
