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

// The dylib's one observation of com.apple.springboard.lockstate (audit R28).
// MFSystemLockStateStartObserving registers once, on the main queue; every
// change is re-posted as MFSystemLockStateDidChangeNotification on the main
// thread with the raw notify state and a fail-closed "locked" flag (a state
// that cannot be read counts as locked). The same token serves the raw-state
// reads the lock-recovery diagnostics make between changes.
FOUNDATION_EXPORT NSNotificationName const MFSystemLockStateDidChangeNotification;
FOUNDATION_EXPORT NSString * const MFSystemLockStateRawStateKey;   // NSNumber, uint64 notify state
FOUNDATION_EXPORT NSString * const MFSystemLockStateLockedKey;     // NSNumber, BOOL
FOUNDATION_EXPORT uint32_t MFSystemLockStateStartObserving(void);  // notify registration status; idempotent
FOUNDATION_EXPORT uint32_t MFSystemLockStateRegistrationStatus(void);
FOUNDATION_EXPORT BOOL MFSystemLockStateTokenAvailable(void);
FOUNDATION_EXPORT uint32_t MFSystemLockStateReadRawState(uint64_t * _Nullable rawState);  // notify_get_state status, UINT32_MAX without a token

NS_ASSUME_NONNULL_END
