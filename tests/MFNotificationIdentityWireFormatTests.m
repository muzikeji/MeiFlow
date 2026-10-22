// 436: QQ and WeChat share one envelope / material implementation. Everything
// a notification extension and SpringBoard exchange must stay byte-identical
// to what 434 wrote, so this test spells the formats out literally instead of
// going through the shared constants.
#import <Foundation/Foundation.h>
#import <CommonCrypto/CommonHMAC.h>

#import "../QuickReply/Shared/MFNotificationIdentityEnvelope.h"
#import "../QuickReply/Shared/MFNotificationIdentityMaterial.h"

#include <stdlib.h>
#include <sys/stat.h>

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr, "MFNotificationIdentityWireFormat test failed: %s\n", message.UTF8String);
        exit(1);
    }
}

static NSData *MFBytes(uint8_t start, NSUInteger length) {
    NSMutableData *data = [NSMutableData dataWithLength:length];
    uint8_t *bytes = data.mutableBytes;
    for (NSUInteger index = 0; index < length; index += 1) bytes[index] = (uint8_t)(start + index);
    return data;
}

static NSData *MFRecord(const char *magic, NSData *key, NSString *keyID) {
    NSMutableData *record = [NSMutableData dataWithBytes:magic length:8];
    [record appendData:key];
    [record appendData:[keyID dataUsingEncoding:NSUTF8StringEncoding]];
    return record;
}

static NSData *MFFieldHMAC(NSData *key, const char *magic, NSData *value) {
    NSMutableData *message = [NSMutableData dataWithBytes:magic length:8];
    const uint8_t header[4] = {0, 1, 0, 1};
    [message appendBytes:header length:sizeof(header)];
    uint32_t length = CFSwapInt32HostToBig((uint32_t)value.length);
    [message appendBytes:&length length:sizeof(length)];
    [message appendData:value];
    uint8_t digest[CC_SHA256_DIGEST_LENGTH];
    CCHmac(kCCHmacAlgSHA256, key.bytes, key.length, message.bytes, message.length, digest);
    return [NSData dataWithBytes:digest length:sizeof(digest)];
}

static NSURL *MFTemporaryDirectory(void) {
    char templatePath[] = "/private/tmp/mf-notification-wire.XXXXXX";
    char *path = mkdtemp(templatePath);
    MFAssert(path != NULL, @"temporary directory");
    return [NSURL fileURLWithPath:[NSString stringWithUTF8String:path] isDirectory:YES];
}

static void MFCheckPlatform(MFQuickReplyPlatform platform, NSString *name, NSString *prefix,
                            const char *materialMagic, NSString *fileName) {
    NSString *keyID = @"6F9619FF-8B86-D011-B42D-00C04FC964FF";
    NSData *pseudonym = MFBytes(0x10, 32);
    NSString *base64 = [pseudonym base64EncodedStringWithOptions:0];
    NSString *candidate = [NSString stringWithFormat:@"%@:%@:%@", prefix, keyID, base64];
    NSString *namespace = [NSString stringWithFormat:@"com.xcode.meiflow.%@.notificationIdentity.", name];

    // Envelope written by the extension.
    NSDictionary *userInfo = MFNotificationUserInfoByAddingIdentityEnvelope(
        platform, @{@"aps": @{@"alert": @"x"}}, keyID, pseudonym);
    NSDictionary *expected = @{
        @"aps": @{@"alert": @"x"},
        [namespace stringByAppendingString:@"version"]: @1,
        [namespace stringByAppendingString:@"keyID"]: keyID,
        [namespace stringByAppendingString:@"pseudonym"]: pseudonym
    };
    MFAssert([userInfo isEqualToDictionary:expected],
             [name stringByAppendingString:@" envelope keys or values changed"]);

    // An envelope as 434 wrote it, read by SpringBoard.
    NSDictionary *legacy = @{
        [namespace stringByAppendingString:@"version"]: @1,
        [namespace stringByAppendingString:@"keyID"]: keyID,
        [namespace stringByAppendingString:@"pseudonym"]: pseudonym,
        @"other": @"value"
    };
    MFAssert([MFNotificationPseudonymCandidateFromUserInfo(platform, legacy) isEqualToString:candidate],
             [name stringByAppendingString:@" legacy envelope no longer yields the same candidate"]);
    MFAssert([MFNotificationPseudonymCandidateString(platform, keyID, pseudonym) isEqualToString:candidate],
             [name stringByAppendingString:@" candidate string format changed"]);
    MFNotificationIdentityEnvelopeResolution *resolution = MFResolveNotificationIdentityEnvelope(
        platform, @{@"request": @{@"content": @{@"userInfo": legacy}}});
    MFAssert([resolution.candidate isEqualToString:candidate] && !resolution.ambiguous,
             [name stringByAppendingString:@" nested legacy envelope not resolved"]);

    // Key material mirrored by the main App and read by the extension.
    MFAssert([MFNotificationIdentityMaterialFileName(platform) isEqualToString:fileName],
             [name stringByAppendingString:@" material file name changed"]);
    NSURL *directory = MFTemporaryDirectory();
    NSData *key = MFBytes(0xA0, 32);
    NSData *record = MFRecord(materialMagic, key, keyID);
    NSURL *materialURL = [directory URLByAppendingPathComponent:fileName];
    MFAssert([record writeToURL:materialURL atomically:YES] &&
             chmod(materialURL.path.fileSystemRepresentation, 0600) == 0, @"fixture write");
    NSError *error = nil;
    MFNotificationIdentityKeyMaterial *material =
        MFLoadNotificationIdentityMaterialReadOnly(platform, directory, &error);
    MFAssert(material != nil && error == nil && [material.key isEqualToData:key] &&
             [material.keyID isEqualToString:keyID],
             [name stringByAppendingString:@" material written before 436 did not load"]);
    MFAssert([NSFileManager.defaultManager removeItemAtURL:materialURL error:nil] &&
             MFMirrorNotificationIdentityMaterial(platform, key, keyID, directory, &error) &&
             [[NSData dataWithContentsOfURL:materialURL] isEqualToData:record],
             [name stringByAppendingString:@" mirrored material bytes changed"]);
    [NSFileManager.defaultManager removeItemAtURL:directory error:nil];
}

int main(void) {
    @autoreleasepool {
        MFCheckPlatform(MFQuickReplyPlatformQQ, @"qq", @"qqp1", "MFQQNIK1",
                        @"meiflow-qq-notification-identity-v1.bin");
        MFCheckPlatform(MFQuickReplyPlatformWeChat, @"wechat", @"wxnp1", "MFWXNIK1",
                        @"meiflow-wechat-notification-identity-v1.bin");

        // One platform's envelope is never read as the other's.
        NSString *keyID = @"6F9619FF-8B86-D011-B42D-00C04FC964FF";
        NSDictionary *qq = MFNotificationUserInfoByAddingIdentityEnvelope(
            MFQuickReplyPlatformQQ, nil, keyID, MFBytes(1, 32));
        MFAssert(MFNotificationPseudonymCandidateFromUserInfo(MFQuickReplyPlatformWeChat, qq) == nil &&
                 MFResolveNotificationIdentityEnvelope(MFQuickReplyPlatformWeChat, qq).candidate == nil,
                 @"a QQ envelope was read as WeChat");
        MFAssert(MFNotificationUserInfoByAddingIdentityEnvelope(MFQuickReplyPlatformDouyin, nil, keyID, MFBytes(1, 32)) == nil &&
                 MFNotificationIdentityMaterialFileName(MFQuickReplyPlatformDouyin) == nil &&
                 MFNotificationPseudonymCandidateString(MFQuickReplyPlatformUnknown, keyID, MFBytes(1, 32)) == nil,
                 @"platforms without notification identity must get nil");

        // Pseudonym derivations: magic, version 1, one length-prefixed field.
        NSData *key = MFBytes(0x30, 32);
        uint64_t uin = CFSwapInt64HostToBig(123456789012345ULL);
        MFAssert([MFQQNotificationPeerUINPseudonym(key, 123456789012345ULL)
                     isEqualToData:MFFieldHMAC(key, "MFQQNPU1", [NSData dataWithBytes:&uin length:8])],
                 @"QQ peer-UIN pseudonym layout changed");
        NSString *username = @"wxid_example_123";
        MFAssert([MFWeChatNotificationUsernamePseudonym(key, username)
                     isEqualToData:MFFieldHMAC(key, "MFWXNPU1", [username dataUsingEncoding:NSUTF8StringEncoding])],
                 @"WeChat username pseudonym layout changed");
        puts("MFNotificationIdentityWireFormat tests passed");
    }
    return 0;
}
