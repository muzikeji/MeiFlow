#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Evidence-only observer for the adjacent SBMainWorkspace application-
// activation execute/select/set-current boundaries. Every hook forwards the
// original arguments exactly once and returns the original result unchanged.
@interface MFWorkspaceAppActivationTransactionObserver : NSObject

+ (instancetype)sharedObserver;
- (void)start;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
