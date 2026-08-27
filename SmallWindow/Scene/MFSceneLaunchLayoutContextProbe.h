#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// SpringBoard-only evidence for locating the system builder that turns a
// target App layout into a fully oriented Scene launch context. This probe
// inventories Objective-C metadata and invokes exact zero-argument getters;
// it never constructs, mutates, or commits a Workspace/layout transaction.
@interface MFSceneLaunchLayoutContextProbe : NSObject

+ (instancetype)sharedProbe;

- (void)start;

- (void)observeProviderWorkspaceRequest:(nullable id)workspaceRequest
                      applicationContext:(nullable id)applicationContext
                             sceneEntity:(nullable id)sceneEntity
                        bundleIdentifier:(NSString *)bundleIdentifier
                                   stage:(NSString *)stage;

- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
