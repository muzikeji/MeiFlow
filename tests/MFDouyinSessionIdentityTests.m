#import "../QuickReply/Shared/MFDouyinSessionIdentity.h"
#import "../QuickReply/Shared/MFQuickReplyPseudonymKeyMaterial.h"

#import <Foundation/Foundation.h>
#include <sys/stat.h>
#include <unistd.h>

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr, "MFDouyinSessionIdentity test failed: %s\n", message.UTF8String);
        exit(1);
    }
}

static mode_t MFMode(NSURL *url) {
    struct stat status = {0};
    return lstat(url.path.fileSystemRepresentation, &status) == 0 ? (status.st_mode & 0777) : 0;
}

int main(void) {
    @autoreleasepool {
        NSURL *root = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:
            [@"mf-douyin-identity-" stringByAppendingString:NSUUID.UUID.UUIDString]] isDirectory:YES];
        [NSFileManager.defaultManager createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:nil];
        NSURL *directory = [root URLByAppendingPathComponent:@"MeiFlowQuickReplyIdentity" isDirectory:YES];

        // Key material: created once (0700 / 0600), then read back unchanged.
        NSError *error = nil;
        MFQuickReplyPseudonymKeyMaterial *created =
            [MFQuickReplyPseudonymKeyMaterial loadOrCreateNamed:@"douyin" magic:@"MFPSKEY1" inDirectoryURL:directory error:&error];
        NSURL *file = [directory URLByAppendingPathComponent:@"douyin-pseudonym-material-v1.bin"];
        MFAssert(created.key.length == 32 && [[NSUUID alloc] initWithUUIDString:created.keyID] != nil && error == nil,
                 @"a new key and key ID are created");
        MFAssert(MFMode(directory) == 0700 && MFMode(file) == 0600, @"directory 0700, file 0600");
        MFQuickReplyPseudonymKeyMaterial *reloaded =
            [MFQuickReplyPseudonymKeyMaterial loadOrCreateNamed:@"douyin" magic:@"MFPSKEY1" inDirectoryURL:directory error:&error];
        MFAssert([reloaded.key isEqualToData:created.key] && [reloaded.keyID isEqualToString:created.keyID],
                 @"the persisted key is read back, not replaced");
        MFQuickReplyPseudonymKeyMaterial *other =
            [MFQuickReplyPseudonymKeyMaterial loadOrCreateNamed:@"qq2" magic:@"MFPSKEY1" inDirectoryURL:directory error:&error];
        MFAssert(other != nil && ![other.key isEqualToData:created.key], @"each name has its own key");
        MFAssert([MFQuickReplyPseudonymKeyMaterial loadOrCreateNamed:@"../x" magic:@"MFPSKEY1" inDirectoryURL:directory error:&error] == nil &&
                     error != nil,
                 @"names are plain lowercase words");
        // A wider mode or a link at the path is refused, never overwritten.
        chmod(file.path.fileSystemRepresentation, 0644);
        error = nil;
        MFAssert([MFQuickReplyPseudonymKeyMaterial loadOrCreateNamed:@"douyin" magic:@"MFPSKEY1" inDirectoryURL:directory error:&error] == nil &&
                     error != nil,
                 @"a file with a wider mode is refused");
        chmod(file.path.fileSystemRepresentation, 0600);
        NSURL *linked = [directory URLByAppendingPathComponent:@"linked-pseudonym-material-v1.bin"];
        symlink(file.path.fileSystemRepresentation, linked.path.fileSystemRepresentation);
        error = nil;
        MFAssert([MFQuickReplyPseudonymKeyMaterial loadOrCreateNamed:@"linked" magic:@"MFPSKEY1" inDirectoryURL:directory error:&error] == nil,
                 @"a symbolic link is refused");
        // Corrupt content is reported, not silently replaced (pin / blacklist would be lost).
        NSMutableData *corrupt = [[NSData dataWithContentsOfURL:file] mutableCopy];
        ((uint8_t *)corrupt.mutableBytes)[0] = 'X';
        [corrupt writeToURL:file atomically:NO];
        chmod(file.path.fileSystemRepresentation, 0600);
        MFAssert([MFQuickReplyPseudonymKeyMaterial loadOrCreateNamed:@"douyin" magic:@"MFPSKEY1" inDirectoryURL:directory error:&error] == nil,
                 @"corrupt material is reported");

        // Pseudonym: deterministic per key and conversation, domain-separated.
        NSData *key = created.key;
        NSData *first = MFDouyinStableSessionPseudonym(key, @"0:1:1001:2002", @"7300000000000000001");
        MFAssert(first.length == 32 &&
                     [first isEqualToData:MFDouyinStableSessionPseudonym(key, @"0:1:1001:2002", @"7300000000000000001")],
                 @"the same conversation always maps to the same pseudonym");
        MFAssert(![first isEqualToData:MFDouyinStableSessionPseudonym(key, @"0:1:1001:2003", @"7300000000000000001")] &&
                     ![first isEqualToData:MFDouyinStableSessionPseudonym(key, @"0:1:1001:2002", @"7300000000000000002")] &&
                     ![first isEqualToData:MFDouyinStableSessionPseudonym(other.key, @"0:1:1001:2002", @"7300000000000000001")],
                 @"either ID or the key changes the pseudonym");
        MFAssert(![MFDouyinStableSessionPseudonym(key, @"ab", @"c") isEqualToData:MFDouyinStableSessionPseudonym(key, @"a", @"bc")],
                 @"fields are length-delimited");
        MFAssert(MFDouyinStableSessionPseudonym([NSData data], @"a", @"b") == nil &&
                     MFDouyinStableSessionPseudonym(key, @"", @"b") == nil &&
                     MFDouyinStableSessionPseudonym(key, @"a|b", @"c") == nil,
                 @"bad keys or IDs give no pseudonym");

        // Notification candidates on both sides meet on the 19-character short ID.
        NSArray *app = MFDouyinNotificationIdentityCandidates(@"0:1:1001:2002", @"7300000000000000001");
        MFAssert([app isEqualToArray:@[@"7300000000000000001", @"douyin|0:1:1001:2002|7300000000000000001"]],
                 @"Douyin offers its short ID and its in-process identity");
        MFAssert([MFDouyinNotificationIdentityCandidates(@"0:1:1001:2002", @"123") isEqualToArray:
                     @[@"douyin|0:1:1001:2002|123"]] &&
                     MFDouyinNotificationIdentityCandidates(@"", @"7300000000000000001").count == 0,
                 @"only a 19-character short ID is offered alone");
        NSArray *thread = MFDouyinNotificationThreadCandidates(@"0:07300000000000000001");
        MFAssert(thread.count == 5 && [thread.firstObject isEqualToString:@"0:07300000000000000001"] &&
                     [thread containsObject:@"7300000000000000001"],
                 @"a 22-character thread offers itself and its four 19-character windows");
        MFAssert(MFDouyinNotificationThreadCandidates(@"short-thread").count == 1 &&
                     MFDouyinNotificationThreadCandidates(nil).count == 0 &&
                     MFDouyinNotificationThreadCandidates(@"").count == 0,
                 @"other threads offer only themselves");
        NSSet *meet = [[NSSet setWithArray:thread] objectsPassingTest:^BOOL(id obj, BOOL *stop) {
            (void)stop; return [app containsObject:obj];
        }];
        MFAssert([meet isEqualToSet:[NSSet setWithObject:@"7300000000000000001"]],
                 @"the two sides share exactly the short ID");

        [NSFileManager.defaultManager removeItemAtURL:root error:nil];
        puts("MFDouyinSessionIdentity tests passed");
    }
    return 0;
}
