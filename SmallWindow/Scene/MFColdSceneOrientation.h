#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Initial settings only, before a target Scene exists. Runtime page requests
// remain a separate authority; this does not rotate a live Scene or workspace.
FOUNDATION_EXPORT BOOL MFSeedColdSceneSettings(
    id detachedMutableSettings,
    NSUInteger supportedOrientations,
    NSInteger workspaceOrientation,
    CGRect fixedDisplayBounds,
    NSDictionary<NSString *, id> * _Nullable * _Nullable details
);

NS_ASSUME_NONNULL_END
