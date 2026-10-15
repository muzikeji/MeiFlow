#import <Foundation/Foundation.h>

#import "MFHostedSceneSession.h"

@class MFSceneSurfaceHandoff;
@class MFSceneSurfaceContainerView;

NS_ASSUME_NONNULL_BEGIN

// Hosted-session adapter for one already-claimed native Scene handoff. It owns
// no launch, owner discovery, routing, geometry policy or fallback.
@interface MFSceneSurfaceHandoffSession : NSObject <MFHostedSceneSession>

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
                                    scene:(id)scene
                              sceneHandle:(id)sceneHandle
                            clientProcess:(id)clientProcess
                              application:(nullable id)application
                                  handoff:(MFSceneSurfaceHandoff *)handoff;
- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
                                    scene:(id)scene
                              sceneHandle:(id)sceneHandle
                            clientProcess:(id)clientProcess
                              application:(nullable id)application
                                  handoff:(MFSceneSurfaceHandoff *)handoff
                             preparedHost:(nullable MFSceneSurfaceContainerView *)preparedHost
    NS_DESIGNATED_INITIALIZER;
/// The exact client process this session was claimed for; with -sceneObject and
/// -sceneHandleObject it lets a same-identity provider replace the presenter.
- (id)clientProcessObject;

@end

NS_ASSUME_NONNULL_END
