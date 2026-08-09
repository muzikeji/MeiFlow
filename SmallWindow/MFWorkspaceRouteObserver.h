#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^MFWorkspaceRouteObservationBlock)(
    NSDictionary<NSString *, id> *snapshot
);

// Read-only observation of SpringBoard's native Workspace open routes.
@interface MFWorkspaceRouteObserver : NSObject

@property (nonatomic, copy, nullable)
    MFWorkspaceRouteObservationBlock observerBlock;

+ (instancetype)sharedObserver;
- (void)installHooks;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
