#import <Foundation/Foundation.h>

#import "MFSceneSessionProviding.h"

NS_ASSUME_NONNULL_BEGIN

// iOS 17 system-owner adapter. Version 0.7.42 keeps the verified Settings
// background gate, then reproduces the complete request -> process launch ->
// update Scene transaction owner chain validated by schemas 12-37. The
// resulting Scene is handed to the already verified system presenter and is
// never created or destroyed through an owner-less fallback.
@interface MFSceneSessionProviderIOS17 : NSObject <MFSceneSessionProviding>
@end

NS_ASSUME_NONNULL_END
