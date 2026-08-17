#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFSystemLockStateResolution) {
    MFSystemLockStateResolutionUnresolved = 0,
    MFSystemLockStateResolutionUnlocked,
    MFSystemLockStateResolutionLocked
};

FOUNDATION_EXPORT MFSystemLockStateResolution MFResolveSystemLockState(
    NSString * _Nullable * _Nullable route
);
FOUNDATION_EXPORT NSString *MFSystemLockStateResolutionName(
    MFSystemLockStateResolution resolution
);

NS_ASSUME_NONNULL_END
