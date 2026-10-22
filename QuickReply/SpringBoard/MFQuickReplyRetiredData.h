#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// What the plaintext records protocol left on a device (retired in 429): the
// SpringBoard-owned Store directory (Douyin's sessions-douyin-v1.plist, plus
// sessions-v2.plist / sessions-qq-v1.plist from older builds) and the
// per-handle Dock pin / blacklist keys of the three platforms.
FOUNDATION_EXPORT NSString * const MFQuickReplyRetiredStoreDirectoryPath;
FOUNDATION_EXPORT NSArray<NSString *> *MFQuickReplyRetiredPreferenceKeys(void);

typedef struct {
    BOOL storeDirectoryRemoved;
    NSUInteger preferenceKeysRemoved;
    BOOL failed;
} MFQuickReplyRetiredDataResult;

// Removes the directory and the keys in `domain`. Idempotent: a clean device
// returns {NO, 0, NO} without writing anything.
FOUNDATION_EXPORT MFQuickReplyRetiredDataResult MFQuickReplyRemoveRetiredData(
    NSString *storeDirectoryPath,
    NSString *preferenceDomain
);

// SpringBoard start: runs the removal above once, off the main thread, on
// the production path and the com.xcode.meiflow domain.
FOUNDATION_EXPORT void MFQuickReplyRemoveRetiredSpringBoardData(void);

NS_ASSUME_NONNULL_END
