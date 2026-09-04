#import <Foundation/Foundation.h>

#import "../QuickReply/MFWeChatStableSessionPseudonym.h"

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
        MFWeChatPseudonymKeyMaterial *first =
            [MFWeChatPseudonymKeyMaterial
                loadOrCreateInDirectoryURL:directory error:&error];
        MFAssert(first != nil && error == nil && first.key.length == 32 &&
                 [[NSUUID alloc] initWithUUIDString:first.keyID] != nil,
                 @"initial WeChat key material creation failed");
        MFWeChatPseudonymKeyMaterial *second =
            [MFWeChatPseudonymKeyMaterial
                loadOrCreateInDirectoryURL:directory error:&error];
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
        MFWeChatPseudonymKeyMaterial *defaultsFirst =
            [MFWeChatPseudonymKeyMaterial
                loadOrCreateInUserDefaults:defaults error:&error];
        MFAssert(defaultsFirst != nil && error == nil &&
                 defaultsFirst.key.length == 32,
                 @"initial defaults-backed WeChat material creation failed");
        MFWeChatPseudonymKeyMaterial *defaultsSecond =
            [MFWeChatPseudonymKeyMaterial
                loadOrCreateInUserDefaults:defaults error:&error];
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
        MFAssert([MFWeChatPseudonymKeyMaterial
                    loadOrCreateInUserDefaults:invalidDefaults
                                         error:&error] == nil && error != nil,
                 @"invalid defaults-backed WeChat material was rotated");
        [defaults removePersistentDomainForName:suiteName];
        [invalidDefaults removePersistentDomainForName:invalidSuiteName];

        puts("MFWeChatStableSessionPseudonym tests passed");
    }
    return 0;
}
