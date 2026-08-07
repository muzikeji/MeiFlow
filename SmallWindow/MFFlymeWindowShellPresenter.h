#import <Foundation/Foundation.h>

#import "MFSmallWindowPresenting.h"

NS_ASSUME_NONNULL_BEGIN

@interface MFFlymeWindowShellPresenter : NSObject <MFSmallWindowPresenting>

- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
