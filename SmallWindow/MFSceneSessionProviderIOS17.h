#import <Foundation/Foundation.h>

#import "MFSceneSessionProviding.h"

NS_ASSUME_NONNULL_BEGIN

// iOS 17 ABI/evidence adapter retained for the remaining generic provider
// contract and rejected-route diagnostics. Production foreground, cold and
// warm-background opens use MFSceneSurfaceHandoffSessionProvider.
@interface MFSceneSessionProviderIOS17 : NSObject <MFSceneSessionProviding>

@end

NS_ASSUME_NONNULL_END
