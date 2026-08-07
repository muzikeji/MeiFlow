#import <Foundation/Foundation.h>

#import "MFSceneSessionProviding.h"

NS_ASSUME_NONNULL_BEGIN

// iOS 17 system-owner adapter. Version 0.7.49 retains the verified cold entity
// and handle owner lease in the long-lived provider. Hot reuse must match that
// exact lease and the same running process before rebuilding the full owner-bound
// Scene definition/parameters transaction for the same Scene. It does not relaunch
// the existing process, create a second Scene, or directly activate FBScene.
@interface MFSceneSessionProviderIOS17 : NSObject <MFSceneSessionProviding>
@end

NS_ASSUME_NONNULL_END
