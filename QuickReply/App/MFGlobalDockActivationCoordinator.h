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

// QQ's App-native notification routes own their tab/navigation transition.
// This validates and captures a cross-tab return context without selecting
// the message tab, dismissing a modal, or otherwise revealing the list first.
- (BOOL)prepareNativeRouteContextForSurface:
    (nullable id)navigationController;

// A return context exists only when Dock activation selected a different App
// tab. Platform adapters bracket their one native route so an intermediate
// list appearance during conversation replacement cannot restore too early.
- (void)beginNavigationActivationForSurface:
    (nullable id)navigationController;
- (void)completeNavigationActivationForSurface:
            (nullable id)navigationController
                                      accepted:(BOOL)accepted;

// Called only after the platform has independently verified that its message
// navigation is back at the native list root. Returns YES after restoring the
// original tab and consuming the one process-local return context.
- (BOOL)restoreOriginIfNavigationReturnedToRoot:
    (nullable id)navigationController;

// Pre-render counterpart used from the exact QQ list root's viewWillAppear.
// The viewDidAppear method above remains a fail-safe if UIKit has not yet
// committed the root stack when the earlier observation arrives.
- (BOOL)restoreOriginIfNavigationWillRevealRoot:
    (nullable id)navigationController;

@end

NS_ASSUME_NONNULL_END
