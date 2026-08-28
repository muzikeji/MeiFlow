#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Evidence-only observer for Scene-handle resolution and the generic
// Workspace execute/preflight boundaries that precede App activation.
// Every hook forwards the original arguments exactly once and returns the
// original result unchanged.
@interface MFWorkspaceApplicationLaunchPreparationObserver : NSObject

+ (instancetype)sharedObserver;
- (void)start;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
