#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
// Observation lifetime only; no Scene activation, close, or execution lease.
@interface MFWorkspaceVisualTransferMonitor : NSObject
- (instancetype)initWithDeadline:(NSTimeInterval)deadline evaluate:(BOOL (^)(void))evaluate;
- (void)invalidate;
@end
NS_ASSUME_NONNULL_END
