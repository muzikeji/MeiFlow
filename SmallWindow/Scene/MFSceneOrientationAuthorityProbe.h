#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// SpringBoard-only, bounded evidence for comparing a native Home/MainTransition
// portrait->landscape App launch with MeiFlow's DirectSystemScene path.
// The probe invokes exact zero-argument getters only and never mutates a Scene,
// layout state, presentation context, or App client geometry.
@interface MFSceneOrientationAuthorityProbe : NSObject

+ (instancetype)sharedProbe;

- (void)start;

- (void)observeFrontDisplay:(nullable id)frontDisplay
           bundleIdentifier:(NSString *)bundleIdentifier
       frontmostApplication:(BOOL)frontmostApplication;

- (void)observeWorkspaceRoute:(NSString *)route
                        stage:(NSString *)stage
       targetBundleIdentifier:(NSString *)targetBundleIdentifier
                      request:(nullable id)request
                      options:(nullable id)options
                   activation:(nullable id)activation
                       origin:(nullable id)origin
                       result:(nullable id)result;

- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
