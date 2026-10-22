// The small window's preference names (audit D2 / D18, 2026-10-22): every
// read and write goes through Runtime/MFPreferences, the dylib's one
// CFPreferences access. The names stay so slices and fixtures compile.
#import <Foundation/Foundation.h>
#if __has_include(<UIKit/UIKit.h>)
#import <UIKit/UIKit.h>
#else
@class UIImage;
@class UIGestureRecognizer;
@class UIWindowScene;
#endif

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT void MFSmallWindowSynchronizePreferences(void);
FOUNDATION_EXPORT BOOL MFSmallWindowPreferenceBool(NSString *key,
                                                   BOOL defaultValue);
FOUNDATION_EXPORT CGFloat MFSmallWindowPreferenceCGFloat(NSString *key,
                                                         CGFloat defaultValue);
FOUNDATION_EXPORT void MFSetSmallWindowPreferenceCGFloat(NSString *key,
                                                         CGFloat value);
// All floating Apps share one geometry source. When the global component has
// not been written yet, the first attached App may seed it from its legacy
// per-bundle component so upgrades do not jump before the user's next edit.
FOUNDATION_EXPORT NSString *MFSmallWindowGlobalGeometryPreferenceKey(
    NSString *component
);
FOUNDATION_EXPORT CGFloat MFSmallWindowGlobalGeometryPreferenceCGFloat(
    NSString *component,
    NSString *legacyBundleIdentifier,
    CGFloat defaultValue
);
FOUNDATION_EXPORT void MFSetSmallWindowGlobalGeometryPreferenceCGFloat(
    NSString *component,
    CGFloat value
);
// Commit a related placement and its migration marker as one preference batch.
FOUNDATION_EXPORT BOOL MFSetSmallWindowGlobalGeometryPreferenceValues(
    NSDictionary<NSString *, NSNumber *> *values
);

NS_ASSUME_NONNULL_END
