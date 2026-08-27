#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// SpringBoard-only pass-through evidence for the system's
// SBWorkspaceTransitionRequest application-context builder. The observer
// forwards the original block unchanged, calls the original exactly once,
// and records value-only before/after snapshots without mutating a request.
@interface MFWorkspaceApplicationContextBuilderObserver : NSObject

+ (instancetype)sharedObserver;

- (void)start;

- (void)observeFrontDisplayForBundleIdentifier:(NSString *)bundleIdentifier
                           frontmostApplication:(BOOL)frontmostApplication;

- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
