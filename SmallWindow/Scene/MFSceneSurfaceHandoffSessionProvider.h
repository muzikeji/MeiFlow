#import <Foundation/Foundation.h>

#import "MFSceneSessionProviding.h"

NS_ASSUME_NONNULL_BEGIN

// Exact-identity provider for the application -> Home handoff only. It waits
// for the owner hook's one-shot publication and has no legacy fallback.
@interface MFSceneSurfaceHandoffSessionProvider : NSObject
    <MFSceneSessionProviding>

@property (nonatomic, assign) BOOL preparesPresentationBeforeActivation;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithExpectedScene:(id)scene
                         expectedHandle:(id)handle
                  expectedClientProcess:(id)clientProcess
    NS_DESIGNATED_INITIALIZER;

@end
NS_ASSUME_NONNULL_END
