#import "../QuickReply/Shared/MFQuickReplyPseudonymPreferences.h"

@interface MFQuickReplyPseudonymPreferences (PlatformNamespaceTesting)
- (nullable instancetype)initWithApplicationID:(NSString *)applicationID
                            preferenceNamespace:(NSString *)preferenceNamespace;
@end

FOUNDATION_EXPORT MFQuickReplyPseudonymPreferences * _Nullable
MFQuickReplyPseudonymPreferencesForBundleIdentifier(
    NSString *bundleIdentifier
);

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFQQPseudonymousDockPreferencesTests failed: %@", message);
        exit(1);
    }
}

static NSData *MFPseudonym(uint8_t byte) {
    NSMutableData *data = [NSMutableData dataWithLength:32];
    memset(data.mutableBytes, byte, data.length);
    return data;
}

int main(void) {
    @autoreleasepool {
        NSString *domain = [@"com.xcode.meiflow.tests."
            stringByAppendingString:NSUUID.UUID.UUIDString];
        MFQuickReplyPseudonymPreferences *preferences =
            [[MFQuickReplyPseudonymPreferences alloc]
                initWithApplicationID:domain];
        NSString *keyA = NSUUID.UUID.UUIDString;
        NSString *keyB = NSUUID.UUID.UUIDString;
        NSData *sessionA = MFPseudonym(0x11);
        NSData *sessionB = MFPseudonym(0x22);

        MFAssert([preferences bindPseudonymKeyID:keyA],
                 @"initial key bind failed");
        MFAssert([[preferences boundPseudonymKeyID] isEqualToString:keyA] &&
                 [preferences pinnedPseudonymForKeyID:keyA] == nil &&
                 [preferences blacklistedPseudonymsForKeyID:keyA].count == 0,
                 @"initial namespace is not empty");

        BOOL pinnedAfter = NO;
        MFAssert([preferences togglePinnedPseudonym:sessionA
                                             keyID:keyA
                                       pinnedAfter:&pinnedAfter] &&
                 pinnedAfter,
                 @"pin toggle-on failed");
        MFQuickReplyPseudonymPreferences *reloaded =
            [[MFQuickReplyPseudonymPreferences alloc]
                initWithApplicationID:domain];
        MFAssert([[reloaded pinnedPseudonymForKeyID:keyA]
                    isEqualToData:sessionA],
                 @"same-key restart did not restore the pin");
        MFAssert([reloaded togglePinnedPseudonym:sessionA
                                             keyID:keyA
                                       pinnedAfter:&pinnedAfter] &&
                 !pinnedAfter &&
                 [reloaded pinnedPseudonymForKeyID:keyA] == nil,
                 @"second toggle did not clear the pin");

        MFAssert([reloaded addBlacklistedPseudonym:sessionA keyID:keyA] &&
                 [reloaded addBlacklistedPseudonym:sessionA keyID:keyA] &&
                 [reloaded addBlacklistedPseudonym:sessionB keyID:keyA] &&
                 [reloaded blacklistedPseudonymsForKeyID:keyA].count == 2,
                 @"blacklist add/dedup failed");
        MFAssert(![reloaded addBlacklistedPseudonym:MFPseudonym(0x33)
                                                   keyID:keyB],
                 @"wrong key ID mutated the active namespace");
        MFAssert([reloaded bindPseudonymKeyID:keyB] &&
                 [[reloaded boundPseudonymKeyID] isEqualToString:keyB] &&
                 [reloaded pinnedPseudonymForKeyID:keyB] == nil &&
                 [reloaded blacklistedPseudonymsForKeyID:keyB].count == 0,
                 @"key rotation did not atomically purge old preferences");

        MFAssert([reloaded addBlacklistedPseudonym:sessionB keyID:keyB] &&
                 [reloaded clearBlacklistedPseudonymsForKeyID:keyB] &&
                 [reloaded blacklistedPseudonymsForKeyID:keyB].count == 0,
                 @"clear-all failed");
        MFAssert(!MFQuickReplyStablePseudonymIsValid(
                    [NSMutableData dataWithLength:31]) &&
                 MFQuickReplyStablePseudonymIsValid(sessionA),
                 @"stable pseudonym validator is not exact");

        NSString *sharedDomain = [@"com.xcode.meiflow.platform-tests."
            stringByAppendingString:NSUUID.UUID.UUIDString];
        MFQuickReplyPseudonymPreferences *qqPreferences =
            [[MFQuickReplyPseudonymPreferences alloc]
                initWithApplicationID:sharedDomain
                  preferenceNamespace:@"QQ.v2"];
        MFQuickReplyPseudonymPreferences *wechatPreferences =
            [[MFQuickReplyPseudonymPreferences alloc]
                initWithApplicationID:sharedDomain
                  preferenceNamespace:@"WeChat.v2"];
        NSString *qqKeyID = NSUUID.UUID.UUIDString;
        NSString *wechatKeyID = NSUUID.UUID.UUIDString;
        MFAssert(qqPreferences != nil && wechatPreferences != nil &&
                 [qqPreferences bindPseudonymKeyID:qqKeyID] &&
                 [wechatPreferences bindPseudonymKeyID:wechatKeyID],
                 @"platform preference namespaces did not bind");
        MFAssert([qqPreferences togglePinnedPseudonym:sessionA
                                             keyID:qqKeyID
                                       pinnedAfter:NULL] &&
                 [wechatPreferences togglePinnedPseudonym:sessionB
                                                  keyID:wechatKeyID
                                            pinnedAfter:NULL],
                 @"platform preference namespaces did not persist pins");
        MFAssert([[qqPreferences pinnedPseudonymForKeyID:qqKeyID]
                    isEqualToData:sessionA] &&
                 [[wechatPreferences pinnedPseudonymForKeyID:wechatKeyID]
                    isEqualToData:sessionB] &&
                 [qqPreferences pinnedPseudonymForKeyID:wechatKeyID] == nil &&
                 [wechatPreferences pinnedPseudonymForKeyID:qqKeyID] == nil,
                 @"QQ and WeChat preferences leaked across namespaces");
        MFAssert(MFQuickReplyPseudonymPreferencesForBundleIdentifier(
                     @"com.tencent.mqq") != nil &&
                 MFQuickReplyPseudonymPreferencesForBundleIdentifier(
                     @"com.tencent.xin") != nil &&
                 MFQuickReplyPseudonymPreferencesForBundleIdentifier(
                     @"com.tencent.mqq") !=
                    MFQuickReplyPseudonymPreferencesForBundleIdentifier(
                     @"com.tencent.xin") &&
                 MFQuickReplyPseudonymPreferencesForBundleIdentifier(
                     @"com.ss.iphone.ugc.Aweme") ==
                    [MFQuickReplyPseudonymPreferences douyinProductionPreferences] &&
                 MFQuickReplyPseudonymPreferencesForBundleIdentifier(
                     @"com.ss.iphone.ugc.Aweme") !=
                    MFQuickReplyPseudonymPreferencesForBundleIdentifier(
                     @"com.tencent.mqq") &&
                 MFQuickReplyPseudonymPreferencesForBundleIdentifier(
                     @"com.apple.MobileSMS") == nil,
                 @"live-v2 preference owner selection is not platform exact");

        NSLog(@"MFQQPseudonymousDockPreferencesTests passed");
    }
    return 0;
}
