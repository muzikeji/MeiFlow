#import <Foundation/Foundation.h>

#import "MFQuickSessionDockHosting.h"

NS_ASSUME_NONNULL_BEGIN

// SpringBoard-side value/UI coordinator. It knows opaque handles and bounded
// avatar bytes only; platform-private contacts and navigation never cross this
// boundary. A protocol-owned host keeps this feature independent from the
// concrete SmallWindow shell implementation.
@interface MFQuickSessionDockCoordinator : NSObject

+ (instancetype)sharedCoordinator;
+ (nullable instancetype)coordinatorForBundleIdentifier:
    (NSString *)bundleIdentifier;
- (void)start;
- (void)attachPresenter:
    (nullable id<MFQuickSessionDockHosting>)presenter;
- (void)detachPresenterIfCurrent:
    (id<MFQuickSessionDockHosting>)presenter;

@end

NS_ASSUME_NONNULL_END
