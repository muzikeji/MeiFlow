#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#import "MFSmallWindowStartupRoleGeometry.h"

NS_ASSUME_NONNULL_BEGIN

@class MFPassThroughWindow;
@class MFSmallWindowShellPresenter;

// Owns the bounded visual placeholder shown while a real App Surface is being
// prepared. It never starts an App, resolves a Scene, snapshots Home, or owns
// input outside the final small-window card.
@interface MFStartupPlaceholderController : NSObject

@property (nonatomic, strong, readonly, nullable)
    MFPassThroughWindow *window;
@property (nonatomic, strong, readonly, nullable) UIView *contentView;
@property (nonatomic, copy, readonly) NSDictionary<NSString *, id> *metadata;
@property (nonatomic, assign, readonly) NSUInteger generation;

- (BOOL)showForBundleIdentifier:(NSString *)bundleIdentifier
                            role:(MFSmallWindowStartupRole)role;

- (nullable NSDictionary<NSString *, id> *)reconcileForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                nativeHostSize:
        (CGSize)nativeHostSize
                                                     role:
        (MFSmallWindowStartupRole)role
                                                presenter:
        (MFSmallWindowShellPresenter *)presenter;

- (void)setSystemSwitcherVisuallyOccluded:(BOOL)occluded;
- (void)hideAnimated:(BOOL)animated;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
