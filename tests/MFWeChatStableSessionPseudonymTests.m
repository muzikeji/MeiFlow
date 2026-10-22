#import <Foundation/Foundation.h>

#import "../QuickReply/WeChat/MFWeChatStableSessionPseudonym.h"
#import "../QuickReply/Shared/MFQuickReplyPseudonymKeyMaterial.h"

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

        // B22 (1.0.4-002): a record WeChat wrote into its standard defaults
        // from 234 on moves into the container file unchanged on the first
        // load, and the defaults entry is removed so it stops travelling with
        // the App backup.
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
        NSURL *migrationRoot = MFTemporaryDirectory();
        NSURL *migrationDirectory = [migrationRoot URLByAppendingPathComponent:@"keys" isDirectory:YES];
        NSURL *migratedURL = [migrationDirectory URLByAppendingPathComponent:@"wechat-pseudonym-material-v1.bin"];
        error = nil;
        MFQuickReplyPseudonymKeyMaterial *migrated = [MFQuickReplyPseudonymKeyMaterial
            loadOrCreateNamed:@"wechat" magic:@"MFWXKEY1" inDirectoryURL:migrationDirectory
            migratingFromUserDefaults:legacyDefaults defaultsKey:MFWeChatDefaultsKey error:&error];
        MFAssert(migrated != nil && error == nil &&
                 [migrated.key isEqualToData:[NSData dataWithBytes:legacyKey length:sizeof(legacyKey)]] &&
                 [migrated.keyID isEqualToString:legacyKeyID],
                 @"the legacy defaults record did not move into the file unchanged");
        MFAssert(lstat(migratedURL.path.fileSystemRepresentation, &status) == 0 &&
                 (status.st_mode & 0777) == 0600 && status.st_size == 76 &&
                 [[NSData dataWithContentsOfURL:migratedURL] isEqualToData:legacyRecord],
                 @"the migrated file is not the exact legacy record");
        MFAssert([legacyDefaults objectForKey:MFWeChatDefaultsKey] == nil,
                 @"the defaults entry must be removed once the file holds the record");
        MFQuickReplyPseudonymKeyMaterial *reloaded = [MFQuickReplyPseudonymKeyMaterial
            loadOrCreateNamed:@"wechat" magic:@"MFWXKEY1" inDirectoryURL:migrationDirectory
            migratingFromUserDefaults:legacyDefaults defaultsKey:MFWeChatDefaultsKey error:&error];
        MFAssert(reloaded != nil && error == nil &&
                 [reloaded.key isEqualToData:migrated.key] && [reloaded.keyID isEqualToString:migrated.keyID],
                 @"reloading after the migration changed the key");
        // A file that already exists wins over a defaults record; the defaults
        // entry is still removed.
        [legacyDefaults setObject:legacyRecord forKey:MFWeChatDefaultsKey];
        NSMutableData *otherRecord = [NSMutableData dataWithBytes:"MFWXKEY1" length:8];
        uint8_t otherKey[32]; for (NSUInteger index = 0; index < sizeof(otherKey); index += 1) otherKey[index] = (uint8_t)(0x80 + index);
        [otherRecord appendBytes:otherKey length:sizeof(otherKey)];
        [otherRecord appendData:[@"7B5D2E88-1B0E-4F7B-9E8A-2C6D5F3A1B2C" dataUsingEncoding:NSUTF8StringEncoding]];
        [legacyDefaults setObject:otherRecord forKey:MFWeChatDefaultsKey];
        MFQuickReplyPseudonymKeyMaterial *fileWins = [MFQuickReplyPseudonymKeyMaterial
            loadOrCreateNamed:@"wechat" magic:@"MFWXKEY1" inDirectoryURL:migrationDirectory
            migratingFromUserDefaults:legacyDefaults defaultsKey:MFWeChatDefaultsKey error:&error];
        MFAssert(fileWins != nil && [fileWins.keyID isEqualToString:legacyKeyID] &&
                 [legacyDefaults objectForKey:MFWeChatDefaultsKey] == nil,
                 @"an existing file must win over a defaults record and the defaults entry must go");
        [[NSFileManager defaultManager] removeItemAtURL:migrationRoot error:nil];
        // An invalid or foreign-magic legacy record is an error, never replaced.
        NSURL *invalidRoot = MFTemporaryDirectory();
        NSURL *invalidDirectory = [invalidRoot URLByAppendingPathComponent:@"keys" isDirectory:YES];
        [legacyDefaults setObject:[NSData dataWithBytes:"bad" length:3] forKey:MFWeChatDefaultsKey];
        error = nil;
        MFAssert([MFQuickReplyPseudonymKeyMaterial loadOrCreateNamed:@"wechat" magic:@"MFWXKEY1" inDirectoryURL:invalidDirectory
                    migratingFromUserDefaults:legacyDefaults defaultsKey:MFWeChatDefaultsKey error:&error] == nil &&
                 error != nil && [[legacyDefaults objectForKey:MFWeChatDefaultsKey] length] == 3 &&
                 lstat([invalidDirectory URLByAppendingPathComponent:@"wechat-pseudonym-material-v1.bin"].path.fileSystemRepresentation, &status) != 0,
                 @"an invalid legacy record was replaced or migrated");
        [legacyDefaults setObject:legacyRecord forKey:MFWeChatDefaultsKey];
        error = nil;
        MFAssert([MFQuickReplyPseudonymKeyMaterial loadOrCreateNamed:@"wechat" magic:@"MFQQKEY1" inDirectoryURL:invalidDirectory
                    migratingFromUserDefaults:legacyDefaults defaultsKey:MFWeChatDefaultsKey error:&error] == nil &&
                 error != nil && [[legacyDefaults objectForKey:MFWeChatDefaultsKey] isEqualToData:legacyRecord],
                 @"a WeChat record must not migrate under another magic");
        [[NSFileManager defaultManager] removeItemAtURL:invalidRoot error:nil];
        [legacyDefaults removePersistentDomainForName:legacySuiteName];

        puts("MFWeChatStableSessionPseudonym tests passed");
    }
    return 0;
}
