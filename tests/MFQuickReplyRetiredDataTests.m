#import <Foundation/Foundation.h>

#import "../QuickReply/SpringBoard/MFQuickReplyRetiredData.h"

// Real MFQuickReplyRemoveRetiredData against a temporary directory and a
// throwaway preference domain (429).

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFQuickReplyRetiredDataTests failed: %@", message);
        exit(1);
    }
}

static id MFCopyValue(NSString *key, NSString *domain) {
    return CFBridgingRelease(CFPreferencesCopyAppValue(
        (__bridge CFStringRef)key, (__bridge CFStringRef)domain));
}

static void MFSetValue(NSString *key, id value, NSString *domain) {
    CFPreferencesSetAppValue((__bridge CFStringRef)key,
                             (__bridge CFPropertyListRef)value,
                             (__bridge CFStringRef)domain);
}

int main(void) {
    @autoreleasepool {
        MFAssert([MFQuickReplyRetiredStoreDirectoryPath isEqualToString:
                     @"/private/var/mobile/Library/Application Support/MeiFlowQuickReplySpringBoard"],
                 @"the production path must be the old SpringBoard Store directory");
        NSArray *expectedKeys = @[
            @"QuickReplyPinnedOpaqueHandle",
            @"QuickReplyPinnedOpaqueHandle.QQ",
            @"QuickReplyPinnedOpaqueHandle.Douyin",
            @"QuickReplyDockBlacklistedOpaqueHandles",
            @"QuickReplyDockBlacklistedOpaqueHandles.QQ",
            @"QuickReplyDockBlacklistedOpaqueHandles.Douyin"
        ];
        MFAssert([MFQuickReplyRetiredPreferenceKeys() isEqualToArray:expectedKeys],
                 @"exactly the six per-handle Dock keys are retired");

        NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:
            [@"mf-retired-data-" stringByAppendingString:NSUUID.UUID.UUIDString]];
        NSString *store = [root stringByAppendingPathComponent:@"MeiFlowQuickReplySpringBoard"];
        NSString *domain = [@"com.xcode.meiflow.test.retired." stringByAppendingString:
            NSUUID.UUID.UUIDString];
        NSFileManager *fileManager = NSFileManager.defaultManager;

        // A clean device: nothing to remove, nothing written.
        MFQuickReplyRetiredDataResult clean = MFQuickReplyRemoveRetiredData(store, domain);
        MFAssert(!clean.storeDirectoryRemoved && clean.preferenceKeysRemoved == 0 &&
                     !clean.failed && ![fileManager fileExistsAtPath:store],
                 @"a clean device must be left untouched");

        // What 0.8.8-428 and older builds leave behind.
        MFAssert([fileManager createDirectoryAtPath:store withIntermediateDirectories:YES
                                         attributes:nil error:NULL],
                 @"fixture directory");
        for (NSString *name in @[@"sessions-douyin-v1.plist", @"sessions-v2.plist",
                                 @"sessions-qq-v1.plist"]) {
            MFAssert([@{@"records": @[@{@"internalUsername": @"douyin|0:1:2|3"}]}
                         writeToFile:[store stringByAppendingPathComponent:name]
                          atomically:YES],
                     @"fixture file");
        }
        for (NSString *key in expectedKeys) {
            MFSetValue(key, [key hasPrefix:@"QuickReplyPinned"] ?
                (id)NSUUID.UUID.UUIDString : (id)@[NSUUID.UUID.UUIDString], domain);
        }
        MFSetValue(@"BarrageEnabled", @YES, domain);
        MFSetValue(@"QuickReplyPseudonymPreferences.Douyin.v2", @{@"keyID": @"x"}, domain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)domain);

        MFQuickReplyRetiredDataResult removed = MFQuickReplyRemoveRetiredData(store, domain);
        MFAssert(removed.storeDirectoryRemoved && removed.preferenceKeysRemoved == 6 &&
                     !removed.failed,
                 @"the Store directory and all six keys must be removed");
        MFAssert(![fileManager fileExistsAtPath:store] && [fileManager fileExistsAtPath:root],
                 @"only the Store directory itself is deleted");
        for (NSString *key in expectedKeys) {
            MFAssert(MFCopyValue(key, domain) == nil, key);
        }
        MFAssert([MFCopyValue(@"BarrageEnabled", domain) isEqual:@YES] &&
                     MFCopyValue(@"QuickReplyPseudonymPreferences.Douyin.v2", domain) != nil,
                 @"unrelated settings and pseudonym preferences must survive");

        // Every later SpringBoard start finds nothing.
        MFQuickReplyRetiredDataResult again = MFQuickReplyRemoveRetiredData(store, domain);
        MFAssert(!again.storeDirectoryRemoved && again.preferenceKeysRemoved == 0 &&
                     !again.failed,
                 @"the cleanup must be idempotent");

        MFSetValue(@"BarrageEnabled", nil, domain);
        MFSetValue(@"QuickReplyPseudonymPreferences.Douyin.v2", nil, domain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)domain);
        [fileManager removeItemAtPath:root error:NULL];
        NSLog(@"MFQuickReplyRetiredDataTests passed");
    }
    return 0;
}
