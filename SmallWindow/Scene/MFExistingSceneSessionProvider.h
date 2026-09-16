#import <Foundation/Foundation.h>
#import "MFSceneSessionProviding.h"

NS_ASSUME_NONNULL_BEGIN

// Cleanup for a Scene created by a cancelled preparation, before it owns a
// visible shell. Reuses the verified exact-Scene lifecycle transaction.
FOUNDATION_EXPORT void MFBackgroundPreparedScene(id scene, id handle, id process,
    MFHostedSceneSessionCloseCompletion _Nullable completion);

// Resumes one already-existing background Scene with its own system settings.
// It never builds a workspace request, launches an App or creates another Scene.
@interface MFExistingSceneSessionProvider : NSObject <MFSceneSessionProviding>
+ (BOOL)canResumeScene:(id)scene handle:(id)handle clientProcess:(id)process;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithExpectedScene:(id)scene handle:(id)handle clientProcess:(id)process;
@end

NS_ASSUME_NONNULL_END
