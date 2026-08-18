#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class MFFlymeWindowShellPresenter;

// SpringBoard-side value/UI coordinator. It knows opaque handles and bounded
// avatar bytes only; platform-private contacts and navigation never cross this
// boundary. The same coordinator contract is reusable by future QQ/Douyin
// transports even though the first transport adapter is WeChat-only.
@interface MFQuickSessionDockCoordinator : NSObject

+ (instancetype)sharedCoordinator;
+ (nullable instancetype)coordinatorForBundleIdentifier:
    (NSString *)bundleIdentifier;
- (void)start;
- (void)attachPresenter:
    (nullable MFFlymeWindowShellPresenter *)presenter;
- (void)detachPresenterIfCurrent:
    (MFFlymeWindowShellPresenter *)presenter;

@end

NS_ASSUME_NONNULL_END
