#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const MFQuickReplyDockPreferenceDomain;
FOUNDATION_EXPORT NSString * const MFQuickReplyDockPreferencesChangedNotification;
FOUNDATION_EXPORT NSString * const MFQuickReplyDockPinnedHandlePreferenceKey;
FOUNDATION_EXPORT NSString * const MFQuickReplyDockFrequentEnabledPreferenceKey;
FOUNDATION_EXPORT NSString * const MFQuickReplyDockBlacklistPreferenceKey;

FOUNDATION_EXPORT BOOL MFQuickReplyDockPersistentHandleIsValid(id value);
FOUNDATION_EXPORT NSString * _Nullable
    MFQuickReplyDockLoadPinnedHandle(void);
FOUNDATION_EXPORT void MFQuickReplyDockSavePinnedHandle(
    NSString * _Nullable handle
);
FOUNDATION_EXPORT BOOL MFQuickReplyDockLoadFrequentEnabled(void);
FOUNDATION_EXPORT NSSet<NSString *> *MFQuickReplyDockLoadBlacklistedHandles(
    void
);
FOUNDATION_EXPORT BOOL MFQuickReplyDockAddBlacklistedHandle(
    NSString *handle
);
FOUNDATION_EXPORT BOOL MFQuickReplyDockRemoveBlacklistedHandle(
    NSString *handle
);

FOUNDATION_EXPORT NSString * _Nullable
MFQuickReplyDockLoadPinnedHandleForBundleIdentifier(
    NSString *bundleIdentifier
);
FOUNDATION_EXPORT void MFQuickReplyDockSavePinnedHandleForBundleIdentifier(
    NSString * _Nullable handle,
    NSString *bundleIdentifier
);
FOUNDATION_EXPORT BOOL
MFQuickReplyDockLoadFrequentEnabledForBundleIdentifier(
    NSString *bundleIdentifier
);
FOUNDATION_EXPORT NSSet<NSString *> *
MFQuickReplyDockLoadBlacklistedHandlesForBundleIdentifier(
    NSString *bundleIdentifier
);
FOUNDATION_EXPORT BOOL
MFQuickReplyDockAddBlacklistedHandleForBundleIdentifier(
    NSString *handle,
    NSString *bundleIdentifier
);
FOUNDATION_EXPORT BOOL
MFQuickReplyDockRemoveBlacklistedHandleForBundleIdentifier(
    NSString *handle,
    NSString *bundleIdentifier
);

NS_ASSUME_NONNULL_END
