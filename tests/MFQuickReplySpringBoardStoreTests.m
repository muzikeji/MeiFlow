#import <Foundation/Foundation.h>

#import "../QuickReply/MFQuickReplySpringBoardStore.h"

#include <sys/stat.h>

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFQuickReplySpringBoardStoreTests failed: %@", message);
        exit(1);
    }
}

static void MFTestEmptyV2StableHandleAndNoV1Migration(void) {
    NSString *directoryName = [NSString stringWithFormat:
        @"meiflow-springboard-store-%@", NSUUID.UUID.UUIDString];
    NSURL *directoryURL = [NSURL fileURLWithPath:
        [NSTemporaryDirectory() stringByAppendingPathComponent:directoryName]
                                      isDirectory:YES];
    NSError *error = nil;
    MFAssert([NSFileManager.defaultManager
        createDirectoryAtURL:directoryURL
        withIntermediateDirectories:YES
        attributes:@{NSFilePosixPermissions: @0700}
        error:&error], @"test directory must be created");

    NSDictionary *legacy = @{
        @"schema": @1,
        @"entries": @[@{@"stableIdentifier": @"legacy-avatar"}]
    };
    NSData *legacyData = [NSPropertyListSerialization
        dataWithPropertyList:legacy
                      format:NSPropertyListBinaryFormat_v1_0
                     options:0
                       error:&error];
    NSURL *legacyURL = [directoryURL
        URLByAppendingPathComponent:@"sessions-v1.plist"];
    MFAssert([legacyData writeToURL:legacyURL options:NSDataWritingAtomic
                              error:&error], @"legacy fixture must write");

    MFQuickReplySpringBoardStore *store =
        [[MFQuickReplySpringBoardStore alloc]
            initWithDirectoryURL:directoryURL
                         fileName:@"sessions-v2.plist"];
    MFAssert(store != nil && store.records.count == 0,
        @"v2 must start empty and must not migrate the v1 fixture");

    NSData *avatarA = [NSData dataWithBytes:"avatar-a" length:8];
    MFQuickReplySpringBoardRecord *first = [store
        upsertInternalUsername:@"wxid_internal_a"
        nickname:@"nickname A"
        avatarData:avatarA
        activationCount:2
        error:&error];
    MFAssert(first != nil && error == nil && first.opaqueHandle.length == 36,
        @"first observation must allocate a UUID opaque handle");
    NSString *firstHandle = first.opaqueHandle;

    NSData *avatarB = [NSData dataWithBytes:"avatar-b" length:8];
    MFQuickReplySpringBoardRecord *updated = [store
        upsertInternalUsername:@"wxid_internal_a"
        nickname:@"nickname B"
        avatarData:avatarB
        activationCount:1
        error:&error];
    MFAssert(updated != nil &&
        [updated.opaqueHandle isEqualToString:firstHandle] &&
        updated.activationCount == 2 &&
        [updated.nickname isEqualToString:@"nickname B"] &&
        [updated.avatarData isEqualToData:avatarB],
        @"same internal username must preserve handle and monotonic count");

    struct stat directoryStatus = {0};
    struct stat fileStatus = {0};
    MFAssert(lstat(directoryURL.path.fileSystemRepresentation,
                   &directoryStatus) == 0 &&
        (directoryStatus.st_mode & 0777) == 0700,
        @"SpringBoard store directory must remain 0700");
    MFAssert(lstat(store.fileURL.path.fileSystemRepresentation,
                   &fileStatus) == 0 &&
        (fileStatus.st_mode & 0777) == 0600,
        @"SpringBoard store file must be 0600");

    MFQuickReplySpringBoardStore *reloaded =
        [[MFQuickReplySpringBoardStore alloc]
            initWithDirectoryURL:directoryURL
                         fileName:@"sessions-v2.plist"];
    MFQuickReplySpringBoardRecord *roundTrip =
        [reloaded recordForInternalUsername:@"wxid_internal_a"];
    MFAssert(roundTrip != nil &&
        [roundTrip.opaqueHandle isEqualToString:firstHandle] &&
        [roundTrip.nickname isEqualToString:@"nickname B"] &&
        [roundTrip.avatarData isEqualToData:avatarB],
        @"v2 record must survive a process-style reload");
    MFAssert([reloaded recordForOpaqueHandle:firstHandle] != nil,
        @"opaque handle lookup must return the same value record");

    NSArray *batch = @[
        @{
            @"internalUsername": @"wxid_batch_b",
            @"nickname": @"nickname batch B",
            @"avatarData": avatarA,
            @"activationCount": @3
        },
        @{
            @"internalUsername": @"wxid_batch_c",
            @"nickname": @"nickname batch C",
            @"avatarData": avatarB,
            @"activationCount": @4
        }
    ];
    NSArray<MFQuickReplySpringBoardRecord *> *batchRecords =
        [store upsertValues:batch error:&error];
    MFAssert(batchRecords.count == 2 && store.records.count == 3,
        @"valid batch must commit all records once");
    NSArray *duplicateBatch = @[
        batch.firstObject,
        batch.firstObject
    ];
    NSUInteger countBeforeRejectedBatch = store.records.count;
    MFAssert([store upsertValues:duplicateBatch error:nil] == nil &&
        store.records.count == countBeforeRejectedBatch,
        @"duplicate username must reject the whole batch atomically");

    NSMutableArray *moreThanLegacyLimit = [NSMutableArray array];
    for (NSUInteger index = 0; index < 40; index += 1) {
        [moreThanLegacyLimit addObject:@{
            @"internalUsername": [NSString stringWithFormat:
                @"wxid_all_visible_%lu", (unsigned long)index],
            @"nickname": @"visible session",
            @"avatarData": avatarA,
            @"activationCount": @0
        }];
    }
    NSArray<MFQuickReplySpringBoardRecord *> *expandedRecords =
        [store upsertValues:moreThanLegacyLimit error:&error];
    MFAssert(expandedRecords.count == 40 && store.records.count == 43,
        @"SpringBoard store must retain visible eligible sessions beyond 32");
    NSString *preservedHandle = expandedRecords.firstObject.opaqueHandle;
    NSArray *replacementValues = @[
        moreThanLegacyLimit.firstObject,
        moreThanLegacyLimit.lastObject
    ];
    NSArray<MFQuickReplySpringBoardRecord *> *replacementRecords =
        [store replaceValues:replacementValues error:&error];
    MFAssert(replacementRecords.count == 2 && store.records.count == 2 &&
        [replacementRecords.firstObject.opaqueHandle
            isEqualToString:preservedHandle],
        @"complete inventory must remove stale records and preserve handles");
    NSArray<MFQuickReplySpringBoardRecord *> *beforeEmptyReplace = store.records;
    MFAssert([store replaceValues:@[] error:nil] == nil &&
        store.records.count == beforeEmptyReplace.count &&
        [store.records.firstObject.opaqueHandle
            isEqualToString:beforeEmptyReplace.firstObject.opaqueHandle],
        @"empty complete inventory must preserve the last known-good store");

    NSMutableData *oversizedAvatar = [NSMutableData dataWithLength:
        MFQuickReplyAvatarByteLimit + 1];
    MFAssert([store upsertInternalUsername:@"wxid_too_large"
        nickname:@"n"
        avatarData:oversizedAvatar
        activationCount:0
        error:nil] == nil,
        @"oversized avatar must fail closed");
    MFAssert([store upsertInternalUsername:@""
        nickname:@"n"
        avatarData:avatarA
        activationCount:0
        error:nil] == nil,
        @"empty internal username must fail closed");

    [NSFileManager.defaultManager removeItemAtURL:directoryURL error:nil];
}

int main(void) {
    @autoreleasepool {
        MFTestEmptyV2StableHandleAndNoV1Migration();
        NSLog(@"MFQuickReplySpringBoardStoreTests passed");
    }
    return 0;
}
