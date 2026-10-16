#import <Foundation/Foundation.h>

#import "../QuickReply/MFWeChatStableSessionPseudonym.h"
#import "../QuickReply/MFQuickReplyPseudonymKeyMaterial.h"

#include <sys/stat.h>
#include <unistd.h>

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr, "MFWeChatStableSessionPseudonym test failed: %s\n",
                message.UTF8String);
        exit(1);
    }
}

static NSURL *MFTemporaryDirectory(void) {
    char templatePath[] = "/private/tmp/mf-wechat-pseudonym.XXXXXX";
    char *path = mkdtemp(templatePath);
    MFAssert(path != NULL, @"temporary directory creation failed");
    return [NSURL fileURLWithPath:[NSString stringWithUTF8String:path]
                     isDirectory:YES];
}

static NSString * const MFWeChatDefaultsKey =
    @"com.xcode.meiflow.quickreply.wechat.pseudonym-material-v1";

static NSString *MFHex(NSData *data) {
    const uint8_t *bytes = data.bytes;
    NSMutableString *value = [NSMutableString
        stringWithCapacity:data.length * 2];
    for (NSUInteger index = 0; index < data.length; index += 1) {
        [value appendFormat:@"%02x", bytes[index]];
    }
    return value;
}

int main(void) {
    @autoreleasepool {
        uint8_t keyBytes[32] = {0};
        for (NSUInteger index = 0; index < sizeof(keyBytes); index += 1) {
            keyBytes[index] = (uint8_t)index;
        }
        NSData *key = [NSData dataWithBytes:keyBytes length:sizeof(keyBytes)];
        NSData *pseudonym = MFWeChatStableSessionPseudonym(
            key, @"wxid_example_123");
        MFAssert(pseudonym.length == 32 &&
                 [[MFHex(pseudonym) lowercaseString] isEqualToString:
                    @"169fb07cb1ee4d71ea7be3cb16796639a6af19965a38f969794e8e498e7cd5a5"],
                 @"hand-derived WeChat HMAC vector changed");
        MFAssert(![pseudonym isEqualToData:MFWeChatStableSessionPseudonym(
                    key, @"wxid_example_456")],
                 @"different WeChat identities share a pseudonym");
        MFAssert(MFWeChatStableSessionPseudonym(
                    [NSData data], @"wxid_example_123") == nil &&
                 MFWeChatStableSessionPseudonym(key, @"") == nil,
                 @"invalid WeChat pseudonym input was accepted");

        NSURL *root = MFTemporaryDirectory();
        NSURL *directory = [root URLByAppendingPathComponent:@"keys"
                                                 isDirectory:YES];
        NSError *error = nil;
        MFQuickReplyPseudonymKeyMaterial *first =
            [MFQuickReplyPseudonymKeyMaterial loadOrCreateNamed:@"wechat" magic:@"MFWXKEY1" inDirectoryURL:directory error:&error];
        MFAssert(first != nil && error == nil && first.key.length == 32 &&
                 [[NSUUID alloc] initWithUUIDString:first.keyID] != nil,
                 @"initial WeChat key material creation failed");
        MFQuickReplyPseudonymKeyMaterial *second =
            [MFQuickReplyPseudonymKeyMaterial loadOrCreateNamed:@"wechat" magic:@"MFWXKEY1" inDirectoryURL:directory error:&error];
        MFAssert([first.key isEqualToData:second.key] &&
                 [first.keyID isEqualToString:second.keyID],
                 @"same-directory reload changed WeChat key material");
        NSURL *materialURL = [directory
            URLByAppendingPathComponent:
                @"wechat-pseudonym-material-v1.bin"];
        struct stat status = {0};
        MFAssert(lstat(materialURL.path.fileSystemRepresentation,
                       &status) == 0 && S_ISREG(status.st_mode) &&
                 (status.st_mode & 0777) == 0600 && status.st_size == 76,
                 @"WeChat key material is not one exact 0600 record");
        [[NSFileManager defaultManager] removeItemAtURL:root error:nil];

        NSString *suiteName = [@"com.xcode.meiflow.tests.wechat-pseudonym."
            stringByAppendingString:NSUUID.UUID.UUIDString];
        NSUserDefaults *defaults = [[NSUserDefaults alloc]
            initWithSuiteName:suiteName];
        [defaults removePersistentDomainForName:suiteName];
        MFQuickReplyPseudonymKeyMaterial *defaultsFirst =
            [MFQuickReplyPseudonymKeyMaterial loadOrCreateWithMagic:@"MFWXKEY1" inUserDefaults:defaults defaultsKey:MFWeChatDefaultsKey error:&error];
        MFAssert(defaultsFirst != nil && error == nil &&
                 defaultsFirst.key.length == 32,
                 @"initial defaults-backed WeChat material creation failed");
        MFQuickReplyPseudonymKeyMaterial *defaultsSecond =
            [MFQuickReplyPseudonymKeyMaterial loadOrCreateWithMagic:@"MFWXKEY1" inUserDefaults:defaults defaultsKey:MFWeChatDefaultsKey error:&error];
        MFAssert([defaultsFirst.key isEqualToData:defaultsSecond.key] &&
                 [defaultsFirst.keyID isEqualToString:defaultsSecond.keyID],
                 @"same defaults domain reload changed WeChat key material");

        NSString *invalidSuiteName =
            [@"com.xcode.meiflow.tests.wechat-pseudonym.invalid."
                stringByAppendingString:NSUUID.UUID.UUIDString];
        NSUserDefaults *invalidDefaults = [[NSUserDefaults alloc]
            initWithSuiteName:invalidSuiteName];
        [invalidDefaults removePersistentDomainForName:invalidSuiteName];
        [invalidDefaults setObject:[NSData dataWithBytes:"bad" length:3]
                            forKey:@"com.xcode.meiflow.quickreply.wechat."
                                   "pseudonym-material-v1"];
        [invalidDefaults synchronize];
        error = nil;
        MFAssert([MFQuickReplyPseudonymKeyMaterial loadOrCreateWithMagic:@"MFWXKEY1" inUserDefaults:invalidDefaults defaultsKey:MFWeChatDefaultsKey error:&error] == nil && error != nil,
                 @"invalid defaults-backed WeChat material was rotated");
        [defaults removePersistentDomainForName:suiteName];
        [invalidDefaults removePersistentDomainForName:invalidSuiteName];

        // 435: a record written by the WeChat implementation of 234-434
        // loads the same key and key ID; another platform's magic is refused.
        NSString *legacySuiteName = [@"com.xcode.meiflow.tests.wechat-pseudonym.legacy."
            stringByAppendingString:NSUUID.UUID.UUIDString];
        NSUserDefaults *legacyDefaults = [[NSUserDefaults alloc] initWithSuiteName:legacySuiteName];
        [legacyDefaults removePersistentDomainForName:legacySuiteName];
        uint8_t legacyKey[32];
        for (NSUInteger index = 0; index < sizeof(legacyKey); index += 1) legacyKey[index] = (uint8_t)(0x40 + index);
        NSString *legacyKeyID = @"3F2504E0-4F89-11D3-9A0C-0305E82C3301";
        NSMutableData *legacyRecord = [NSMutableData dataWithBytes:"MFWXKEY1" length:8];
        [legacyRecord appendBytes:legacyKey length:sizeof(legacyKey)];
        [legacyRecord appendData:[legacyKeyID dataUsingEncoding:NSUTF8StringEncoding]];
        [legacyDefaults setObject:legacyRecord forKey:MFWeChatDefaultsKey];
        error = nil;
        MFQuickReplyPseudonymKeyMaterial *legacy = [MFQuickReplyPseudonymKeyMaterial
            loadOrCreateWithMagic:@"MFWXKEY1" inUserDefaults:legacyDefaults
                      defaultsKey:MFWeChatDefaultsKey error:&error];
        MFAssert(legacy != nil && error == nil &&
                 [legacy.key isEqualToData:[NSData dataWithBytes:legacyKey length:sizeof(legacyKey)]] &&
                 [legacy.keyID isEqualToString:legacyKeyID] &&
                 [[legacyDefaults objectForKey:MFWeChatDefaultsKey] isEqualToData:legacyRecord],
                 @"a WeChat record written before 435 did not load unchanged");
        MFAssert([MFQuickReplyPseudonymKeyMaterial loadOrCreateWithMagic:@"MFQQKEY1"
                    inUserDefaults:legacyDefaults defaultsKey:MFWeChatDefaultsKey error:&error] == nil &&
                 error != nil && [[legacyDefaults objectForKey:MFWeChatDefaultsKey] isEqualToData:legacyRecord],
                 @"a WeChat record must not load or be replaced under another magic");
        [legacyDefaults removePersistentDomainForName:legacySuiteName];

        puts("MFWeChatStableSessionPseudonym tests passed");
    }
    return 0;
}
