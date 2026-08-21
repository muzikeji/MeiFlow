#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^MFGlobalDockSurfaceCompletion)(BOOL ready,
                                               NSString *reasonCode);

// App-process public-UIKit surface preparation shared by WeChat and QQ. It
// never opens a conversation; platform adapters retain their one native route.
@interface MFGlobalDockActivationCoordinator : NSObject

+ (instancetype)sharedCoordinator;

- (BOOL)isNavigationSurfaceReady:(nullable id)navigationController;
- (void)prepareNavigationSurface:(nullable id)navigationController
                       completion:(MFGlobalDockSurfaceCompletion)completion;

@end

NS_ASSUME_NONNULL_END
