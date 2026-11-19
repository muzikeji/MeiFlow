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

        // WeChat's own disk scan empties the key directory (device, 2026-11-19:
        // a key created at 14:51 was gone by the next launch), so the record
        // has a copy in WeChat's standard defaults and the file is rebuilt
        // from it; the key only changes when every home is empty.
        NSString *suiteName = [@"com.xcode.meiflow.tests.wechat-pseudonym."
            stringByAppendingString:NSUUID.UUID.UUIDString];
        NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:suiteName];
        [defaults removePersistentDomainForName:suiteName];
        NSURL *scanRoot = MFTemporaryDirectory();
        NSURL *scanDirectory = [scanRoot URLByAppendingPathComponent:@"keys" isDirectory:YES];
        NSURL *scanFile = [scanDirectory URLByAppendingPathComponent:@"wechat-pseudonym-material-v1.bin"];
        MFQuickReplyPseudonymKeyMaterial * (^load)(MFQuickReplyPseudonymKeyMaterial *, NSError **) =
            ^MFQuickReplyPseudonymKeyMaterial *(MFQuickReplyPseudonymKeyMaterial *recovery, NSError **loadError) {
            return [MFQuickReplyPseudonymKeyMaterial
                loadOrCreateNamed:@"wechat" magic:@"MFWXKEY1" inDirectoryURL:scanDirectory
                copyInUserDefaults:defaults defaultsKey:MFWeChatDefaultsKey recovery:recovery error:loadError];
        };
        error = nil;
        MFQuickReplyPseudonymKeyMaterial *created = load(nil, &error);
        NSData *createdRecord = [NSData dataWithContentsOfURL:scanFile];
        MFAssert(created != nil && error == nil && [created.origin isEqualToString:@"created"] &&
                 createdRecord.length == 76 &&
                 [[defaults objectForKey:MFWeChatDefaultsKey] isEqual:createdRecord],
                 @"a new key is not kept both in the file and in the defaults copy");
        MFQuickReplyPseudonymKeyMaterial *again = load(nil, &error);
        MFAssert([again.origin isEqualToString:@"file"] && [again.keyID isEqualToString:created.keyID],
                 @"an intact file is not the authority");

        [[NSFileManager defaultManager] removeItemAtURL:scanFile error:nil];
        MFQuickReplyPseudonymKeyMaterial *afterScan = load(nil, &error);
        MFAssert(afterScan != nil && error == nil && [afterScan.origin isEqualToString:@"copy"] &&
                 [afterScan.key isEqualToData:created.key] && [afterScan.keyID isEqualToString:created.keyID],
                 @"a file the disk scan removed must come back with the same key and key ID");
        MFAssert(lstat(scanFile.path.fileSystemRepresentation, &status) == 0 &&
                 (status.st_mode & 0777) == 0600 &&
                 [[NSData dataWithContentsOfURL:scanFile] isEqualToData:createdRecord],
                 @"the rebuilt file is not the exact record");
        [[NSFileManager defaultManager] removeItemAtURL:scanDirectory error:nil];
        MFAssert([load(nil, &error).keyID isEqualToString:created.keyID],
                 @"losing the whole directory must not change the key");

        // File and copy both gone: the key another component still holds
        // (WeChat: the app-group mirror) brings the same record back.
        [[NSFileManager defaultManager] removeItemAtURL:scanFile error:nil];
        [defaults removeObjectForKey:MFWeChatDefaultsKey];
        MFQuickReplyPseudonymKeyMaterial *mirror =
            [MFQuickReplyPseudonymKeyMaterial materialWithKey:created.key keyID:created.keyID];
        MFQuickReplyPseudonymKeyMaterial *recovered = load(mirror, &error);
        MFAssert(recovered != nil && [recovered.origin isEqualToString:@"recovery"] &&
                 [recovered.keyID isEqualToString:created.keyID] &&
                 [[NSData dataWithContentsOfURL:scanFile] isEqualToData:createdRecord] &&
                 [[defaults objectForKey:MFWeChatDefaultsKey] isEqual:createdRecord],
                 @"the recovery key did not restore the file and the copy");

        // A file that exists wins over a different copy, and corrects it.
        NSMutableData *otherRecord = [NSMutableData dataWithBytes:"MFWXKEY1" length:8];
        uint8_t otherKey[32]; for (NSUInteger index = 0; index < sizeof(otherKey); index += 1) otherKey[index] = (uint8_t)(0x80 + index);
        [otherRecord appendBytes:otherKey length:sizeof(otherKey)];
        [otherRecord appendData:[@"7B5D2E88-1B0E-4F7B-9E8A-2C6D5F3A1B2C" dataUsingEncoding:NSUTF8StringEncoding]];
        [defaults setObject:otherRecord forKey:MFWeChatDefaultsKey];
        MFAssert([load(mirror, &error).keyID isEqualToString:created.keyID] &&
                 [[defaults objectForKey:MFWeChatDefaultsKey] isEqual:createdRecord],
                 @"an existing file must win over the copy and the recovery key");

        // The copy alone (an upgrade from the builds that kept the record
        // only in defaults, 234 to 1.0.4-002) becomes the file and stays.
        [[NSFileManager defaultManager] removeItemAtURL:scanFile error:nil];
        [defaults setObject:otherRecord forKey:MFWeChatDefaultsKey];
        MFQuickReplyPseudonymKeyMaterial *fromCopy = load(mirror, &error);
        MFAssert([fromCopy.keyID isEqualToString:@"7B5D2E88-1B0E-4F7B-9E8A-2C6D5F3A1B2C"] &&
                 [[NSData dataWithContentsOfURL:scanFile] isEqualToData:otherRecord] &&
                 [[defaults objectForKey:MFWeChatDefaultsKey] isEqual:otherRecord],
                 @"the copy must win over the recovery key and remain");

        // Every home empty (a factory reset removes all three): a new key.
        [[NSFileManager defaultManager] removeItemAtURL:scanFile error:nil];
        [defaults removeObjectForKey:MFWeChatDefaultsKey];
        MFQuickReplyPseudonymKeyMaterial *afterReset = load(nil, &error);
        MFAssert(afterReset != nil && [afterReset.origin isEqualToString:@"created"] &&
                 ![afterReset.keyID isEqualToString:created.keyID] &&
                 ![afterReset.key isEqualToData:created.key],
                 @"a reset must end in a new key");
        [[NSFileManager defaultManager] removeItemAtURL:scanRoot error:nil];

        // An invalid or foreign-magic copy is an error, never replaced.
        NSURL *invalidRoot = MFTemporaryDirectory();
        NSURL *invalidDirectory = [invalidRoot URLByAppendingPathComponent:@"keys" isDirectory:YES];
        [defaults setObject:[NSData dataWithBytes:"bad" length:3] forKey:MFWeChatDefaultsKey];
        error = nil;
        MFAssert([MFQuickReplyPseudonymKeyMaterial loadOrCreateNamed:@"wechat" magic:@"MFWXKEY1" inDirectoryURL:invalidDirectory
                    copyInUserDefaults:defaults defaultsKey:MFWeChatDefaultsKey recovery:mirror error:&error] == nil &&
                 error != nil && [[defaults objectForKey:MFWeChatDefaultsKey] length] == 3 &&
                 lstat([invalidDirectory URLByAppendingPathComponent:@"wechat-pseudonym-material-v1.bin"].path.fileSystemRepresentation, &status) != 0,
                 @"an invalid copy was replaced or used");
        [defaults setObject:otherRecord forKey:MFWeChatDefaultsKey];
        error = nil;
        MFAssert([MFQuickReplyPseudonymKeyMaterial loadOrCreateNamed:@"wechat" magic:@"MFQQKEY1" inDirectoryURL:invalidDirectory
                    copyInUserDefaults:defaults defaultsKey:MFWeChatDefaultsKey recovery:nil error:&error] == nil &&
                 error != nil && [[defaults objectForKey:MFWeChatDefaultsKey] isEqualToData:otherRecord],
                 @"a WeChat record must not be read under another magic");
        [[NSFileManager defaultManager] removeItemAtURL:invalidRoot error:nil];
        [defaults removePersistentDomainForName:suiteName];

        puts("MFWeChatStableSessionPseudonym tests passed");
    }
    return 0;
}
