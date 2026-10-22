#import "../QuickReply/Shared/MFNotificationIdentityMaterial.h"
#import "../QuickReply/WeChat/MFWeChatStableSessionPseudonym.h"

#import <Foundation/Foundation.h>

#include <string.h>

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr,
                "MFWeChatNotificationIdentityMaterial test failed: %s\n",
                message.UTF8String);
        exit(1);
    }
}

static NSURL *MFTemporaryDirectory(void) {
    NSURL *URL = [NSURL fileURLWithPath:[NSTemporaryDirectory()
        stringByAppendingPathComponent:NSUUID.UUID.UUIDString]
                                 isDirectory:YES];
    MFAssert([NSFileManager.defaultManager
        createDirectoryAtURL:URL
  withIntermediateDirectories:NO
                   attributes:@{NSFilePosixPermissions: @0700}
                        error:nil],
        @"temporary material directory creation failed");
    return URL;
}

static NSData *MFKey(uint8_t byte) {
    NSMutableData *key = [NSMutableData dataWithLength:32];
    memset(key.mutableBytes, byte, key.length);
    return key;
}

int main(void) {
    @autoreleasepool {
        NSURL *directoryURL = MFTemporaryDirectory();
        NSString *keyID = @"11111111-2222-3333-4444-555555555555";
        NSError *error = nil;
        MFAssert(MFMirrorNotificationIdentityMaterial(
                     MFQuickReplyPlatformWeChat,
                     MFKey(0x61), keyID, directoryURL, &error) &&
                     error == nil,
                 @"main WeChat could not mirror existing material");
        MFNotificationIdentityKeyMaterial *loaded =
            MFLoadNotificationIdentityMaterialReadOnly(
                MFQuickReplyPlatformWeChat,
                directoryURL, &error);
        MFAssert(loaded != nil && error == nil &&
                     [loaded.key isEqualToData:MFKey(0x61)] &&
                     [loaded.keyID isEqualToString:keyID],
                 @"extension read-only material diverged from the main writer");

        NSData *notificationPseudonym =
            MFWeChatNotificationUsernamePseudonym(
                loaded.key, @"wxid_private_identity");
        NSData *stablePseudonym = MFWeChatStableSessionPseudonym(
            loaded.key, @"wxid_private_identity");
        NSString *candidate =
            MFNotificationPseudonymCandidateString(
                MFQuickReplyPlatformWeChat,
                loaded.keyID, notificationPseudonym);
        MFAssert(notificationPseudonym.length == 32 &&
                     stablePseudonym.length == 32 &&
                     ![notificationPseudonym isEqualToData:stablePseudonym],
                 @"notification and stable-session pseudonyms must be domain separated");
        MFAssert([candidate hasPrefix:@"wxnp1:"] &&
                     [candidate rangeOfString:@"wxid_private_identity"].location ==
                         NSNotFound,
                 @"the wire candidate leaked the raw username");

        NSURL *missingDirectory = MFTemporaryDirectory();
        MFAssert(MFLoadNotificationIdentityMaterialReadOnly(
                     MFQuickReplyPlatformWeChat,
                     missingDirectory, nil) == nil &&
                     ![NSFileManager.defaultManager fileExistsAtPath:
                         [missingDirectory URLByAppendingPathComponent:
                             MFNotificationIdentityMaterialFileName(MFQuickReplyPlatformWeChat)].path],
                 @"the extension reader created missing key material");

        [NSFileManager.defaultManager removeItemAtURL:directoryURL error:nil];
        [NSFileManager.defaultManager removeItemAtURL:missingDirectory error:nil];
        puts("MFWeChatNotificationIdentityMaterial tests passed");
    }
    return 0;
}
