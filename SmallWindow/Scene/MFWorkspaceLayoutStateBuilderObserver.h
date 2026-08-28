#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// SpringBoard-only pass-through evidence for
// -layoutStateForApplicationTransitionContext:. The observer forwards the
// original context unchanged, invokes the original exactly once, and returns the original layout state unchanged. It records value-only before/after data.
@interface MFWorkspaceLayoutStateBuilderObserver : NSObject

+ (instancetype)sharedObserver;

- (void)start;

- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
