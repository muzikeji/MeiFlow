#import <Foundation/Foundation.h>

#import "../QuickReply/MFQuickReplyPersistentStore.h"

#include <sys/stat.h>

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFQuickReplyPersistentStoreTests failed: %@", message);
        exit(1);
    }
}

static NSString *MFStableIdentifier(NSUInteger index) {
    NSMutableString *value = [NSMutableString stringWithCapacity:64];
    for (NSUInteger position = 0; position < 64; position += 1) {
        [value appendFormat:@"%x", (unsigned int)((index + position) & 0xf)];
    }
    return [value copy];
}

static void MFTestValueAndFilesystemContract(void) {
    NSString *directoryName = [NSString stringWithFormat:
        @"meiflow-persistent-%@", NSUUID.UUID.UUIDString];
    NSURL *directoryURL = [NSURL fileURLWithPath:
        [NSTemporaryDirectory() stringByAppendingPathComponent:directoryName]
                                      isDirectory:YES];
    MFQuickReplyPersistentStore *store =
        [[MFQuickReplyPersistentStore alloc]
            initWithDirectoryURL:directoryURL
                         fileName:@"sessions-v1.plist"];
    MFAssert(store != nil, @"test store must initialize without a directory");

    NSData *avatar = [NSData dataWithBytes:"avatar" length:6];
    MFQuickReplyPersistentSession *session =
        [[MFQuickReplyPersistentSession alloc]
            initWithStableIdentifier:MFStableIdentifier(1)
                         avatarData:avatar
                    activationCount:2
                firstObservedSequence:3
                 lastObservedSequence:5];
    MFAssert(session != nil, @"valid value must be accepted");
    NSError *error = nil;
    MFAssert([store upsertSession:session error:&error] && error == nil,
        @"valid value must persist");
    MFAssert(store.sessions.count == 1,
        @"one value must be readable in-process");

    struct stat directoryStatus = {0};
    struct stat fileStatus = {0};
    MFAssert(lstat(directoryURL.path.fileSystemRepresentation,
                   &directoryStatus) == 0 &&
        (directoryStatus.st_mode & 0777) == 0700,
        @"store directory must be private");
    MFAssert(lstat(store.fileURL.path.fileSystemRepresentation,
                   &fileStatus) == 0 && (fileStatus.st_mode & 0777) == 0600,
        @"store file must be private");

    MFQuickReplyPersistentStore *reloaded =
        [[MFQuickReplyPersistentStore alloc]
            initWithDirectoryURL:directoryURL
                         fileName:@"sessions-v1.plist"];
    MFQuickReplyPersistentSession *roundTrip =
        [reloaded sessionForStableIdentifier:session.stableIdentifier];
    MFAssert(roundTrip != nil && roundTrip.activationCount == 2 &&
        [roundTrip.avatarData isEqualToData:avatar],
        @"value-only state must survive a reload");

    MFAssert([[MFQuickReplyPersistentSession alloc]
        initWithStableIdentifier:@"raw-username"
                      avatarData:avatar
                 activationCount:1
             firstObservedSequence:1
              lastObservedSequence:1] == nil,
        @"raw identity must never be accepted");
    NSMutableData *oversized = [NSMutableData dataWithLength:
        MFQuickReplyAvatarByteLimit + 1];
    MFAssert([[MFQuickReplyPersistentSession alloc]
        initWithStableIdentifier:MFStableIdentifier(2)
                      avatarData:oversized
                 activationCount:1
             firstObservedSequence:1
              lastObservedSequence:1] == nil,
        @"oversized avatar must fail closed");

    for (NSUInteger index = 2; index <= 40; index += 1) {
        MFQuickReplyPersistentSession *candidate =
            [[MFQuickReplyPersistentSession alloc]
                initWithStableIdentifier:MFStableIdentifier(index)
                             avatarData:avatar
                        activationCount:index
                    firstObservedSequence:index
                     lastObservedSequence:index];
        MFAssert([store upsertSession:candidate error:&error],
            @"bounded upsert must succeed");
    }
    MFAssert(store.sessions.count <= MFQuickReplyPersistentMaximumSessionCount,
        @"store must retain at most the bounded candidate count");

    [NSFileManager.defaultManager removeItemAtURL:directoryURL error:nil];
}

int main(void) {
    @autoreleasepool {
        MFTestValueAndFilesystemContract();
        NSLog(@"MFQuickReplyPersistentStoreTests passed");
    }
    return 0;
}
