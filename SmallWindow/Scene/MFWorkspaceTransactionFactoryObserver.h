#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// SpringBoard-only pass-through evidence for
// -[SBMainWorkspace _transactionForTransitionRequest:]. The observer forwards
// the original request unchanged, invokes the original exactly once, and returns the original transaction unchanged. It records value-only before/after data.
@interface MFWorkspaceTransactionFactoryObserver : NSObject

+ (instancetype)sharedObserver;

- (void)start;

- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
