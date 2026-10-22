#import "MFQuickReplyRetiredData.h"
#import "../../Runtime/MFConstants.h"

NSString * const MFQuickReplyRetiredStoreDirectoryPath =
    @"/private/var/mobile/Library/Application Support/MeiFlowQuickReplySpringBoard";

NSArray<NSString *> *MFQuickReplyRetiredPreferenceKeys(void) {
    // WeChat used the bare keys, QQ / Douyin a platform suffix.
    return @[
        @"QuickReplyPinnedOpaqueHandle",
        @"QuickReplyPinnedOpaqueHandle.QQ",
        @"QuickReplyPinnedOpaqueHandle.Douyin",
        @"QuickReplyDockBlacklistedOpaqueHandles",
        @"QuickReplyDockBlacklistedOpaqueHandles.QQ",
        @"QuickReplyDockBlacklistedOpaqueHandles.Douyin"
    ];
}

MFQuickReplyRetiredDataResult MFQuickReplyRemoveRetiredData(
    NSString *storeDirectoryPath,
    NSString *preferenceDomain
) {
    MFQuickReplyRetiredDataResult result = {NO, 0, NO};
    NSFileManager *fileManager = NSFileManager.defaultManager;
    if (storeDirectoryPath.length > 0 &&
        [fileManager fileExistsAtPath:storeDirectoryPath]) {
        result.storeDirectoryRemoved =
            [fileManager removeItemAtPath:storeDirectoryPath error:NULL];
        result.failed = !result.storeDirectoryRemoved;
    }
    if (preferenceDomain.length == 0) {
        return result;
    }
    CFStringRef domain = (__bridge CFStringRef)preferenceDomain;
    for (NSString *key in MFQuickReplyRetiredPreferenceKeys()) {
        CFPropertyListRef value = CFPreferencesCopyAppValue(
            (__bridge CFStringRef)key, domain);
        if (value == NULL) {
            continue;
        }
        CFRelease(value);
        CFPreferencesSetAppValue((__bridge CFStringRef)key, NULL, domain);
        result.preferenceKeysRemoved += 1;
    }
    if (result.preferenceKeysRemoved > 0 &&
        !CFPreferencesAppSynchronize(domain)) {
        result.failed = YES;
    }
    return result;
}

void MFQuickReplyRemoveRetiredSpringBoardData(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            MFQuickReplyRetiredDataResult result =
                MFQuickReplyRemoveRetiredData(
                    MFQuickReplyRetiredStoreDirectoryPath,
                    MF_NS(MF_PREFERENCES_DOMAIN));
            if (result.storeDirectoryRemoved ||
                result.preferenceKeysRemoved > 0 || result.failed) {
                NSLog(@"[MeiFlow] quick-reply-retired-data event=removed storeDirectory=%d preferenceKeys=%lu failed=%d identityLogged=0",
                      result.storeDirectoryRemoved,
                      (unsigned long)result.preferenceKeysRemoved,
                      result.failed);
            }
        });
    });
}
