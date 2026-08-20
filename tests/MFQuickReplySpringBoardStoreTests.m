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
    MFAssert(!first.hasUnread,
        @"legacy callers without unread evidence must default to read");
    MFAssert(first.avatarVerified,
        @"the established WeChat provider must remain verified by default");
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

    NSArray<MFQuickReplySpringBoardRecord *> *knownUnread = [store
        upsertValues:@[@{
            @"internalUsername": @"wxid_internal_a",
            @"nickname": @"nickname B",
            @"avatarData": avatarB,
            @"activationCount": @2,
            @"hasUnread": @YES,
            @"unreadStateKnown": @YES
        }]
        error:&error];
    MFAssert(knownUnread.count == 1 && knownUnread.firstObject.hasUnread,
        @"authoritative inventory unread state must be stored");
    NSArray<MFQuickReplySpringBoardRecord *> *unknownUnread = [store
        upsertValues:@[@{
            @"internalUsername": @"wxid_internal_a",
            @"nickname": @"nickname B",
            @"avatarData": avatarB,
            @"activationCount": @2,
            @"hasUnread": @NO,
            @"unreadStateKnown": @NO
        }]
        error:&error];
    MFAssert(unknownUnread.count == 1 && unknownUnread.firstObject.hasUnread,
        @"unknown inventory state must preserve a notification unread mark");
    MFAssert([store setUnreadState:NO forOpaqueHandle:firstHandle
                              error:&error] &&
        ![store recordForOpaqueHandle:firstHandle].hasUnread,
        @"a successful entry must clear unread by opaque handle");
    MFAssert([store setUnreadState:YES forOpaqueHandle:firstHandle
                               error:&error] &&
        [store recordForOpaqueHandle:firstHandle].hasUnread,
        @"a notification must mark unread by opaque handle");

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
        [roundTrip.avatarData isEqualToData:avatarB] &&
        roundTrip.hasUnread,
        @"current record including unread must survive a process-style reload");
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
    MFAssert([store setUnreadState:YES forOpaqueHandle:preservedHandle
                               error:&error],
        @"notification unread must apply to a retained complete-inventory handle");
    NSString *secondHandle = replacementRecords.lastObject.opaqueHandle;
    MFAssert([store setUnreadStatesByOpaqueHandle:@{
            preservedHandle: @NO,
            secondHandle: @YES
        } error:&error] &&
        ![store recordForOpaqueHandle:preservedHandle].hasUnread &&
        [store recordForOpaqueHandle:secondHandle].hasUnread,
        @"authenticated unread deltas must atomically update multiple handles");
    MFAssert(![store setUnreadStatesByOpaqueHandle:@{
            preservedHandle: @YES,
            NSUUID.UUID.UUIDString: @YES
        } error:nil] &&
        ![store recordForOpaqueHandle:preservedHandle].hasUnread,
        @"an unknown handle must reject the entire unread delta");
    MFAssert(![store setUnreadStatesByOpaqueHandle:@{
            preservedHandle: @1
        } error:nil] &&
        ![store recordForOpaqueHandle:preservedHandle].hasUnread,
        @"a non-CFBoolean unread value must reject the entire delta");
    MFAssert([store setUnreadState:YES forOpaqueHandle:preservedHandle
                              error:&error],
        @"notification unread fixture must be restored after delta rejection");
    NSDictionary *unknownUnreadReplacement = @{
        @"internalUsername": moreThanLegacyLimit.firstObject[@"internalUsername"],
        @"nickname": @"visible session",
        @"avatarData": avatarA,
        @"activationCount": @0,
        @"hasUnread": @NO,
        @"unreadStateKnown": @NO
    };
    MFAssert([store upsertValues:@[unknownUnreadReplacement] error:&error]
            .firstObject.hasUnread,
        @"a later unknown rebind must not erase a fast-path unread mark");

    MFAssert([store mergeActivationCountsByOpaqueHandle:@{
            preservedHandle: @9
        } error:&error] && error == nil &&
        [store recordForOpaqueHandle:preservedHandle].activationCount == 9,
        @"authenticated snapshot activity must merge monotonically by handle");
    MFAssert([store mergeActivationCountsByOpaqueHandle:@{
            preservedHandle: @3
        } error:&error] &&
        [store recordForOpaqueHandle:preservedHandle].activationCount == 9,
        @"a stale process count must never reduce persisted activity");
    NSString *unknownHandle = NSUUID.UUID.UUIDString;
    MFAssert(![store mergeActivationCountsByOpaqueHandle:@{
            unknownHandle: @10
        } error:nil] &&
        [store recordForOpaqueHandle:preservedHandle].activationCount == 9,
        @"an unknown activity handle must reject the whole merge");

    NSArray<MFQuickReplySpringBoardRecord *> *blacklistPreserved =
        [store replaceValues:@[moreThanLegacyLimit.lastObject]
     preservingOpaqueHandles:[NSSet setWithObject:preservedHandle]
                       error:&error];
    MFAssert(blacklistPreserved.count == 1 && store.records.count == 2 &&
        [store recordForOpaqueHandle:preservedHandle] != nil &&
        [store recordForOpaqueHandle:preservedHandle].activationCount == 9,
        @"an absent blacklisted handle must retain its value identity record");
    MFQuickReplySpringBoardStore *activityReloaded =
        [[MFQuickReplySpringBoardStore alloc]
            initWithDirectoryURL:directoryURL
                         fileName:@"sessions-v2.plist"];
    MFAssert([activityReloaded
            recordForOpaqueHandle:preservedHandle].activationCount == 9 &&
        [activityReloaded recordForOpaqueHandle:preservedHandle].hasUnread,
        @"activity, unread and blacklist identity must survive reload");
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

static void MFTestSchema2MigratesUnreadToFalse(void) {
    NSString *directoryName = [NSString stringWithFormat:
        @"meiflow-springboard-store-v2-%@", NSUUID.UUID.UUIDString];
    NSURL *directoryURL = [NSURL fileURLWithPath:
        [NSTemporaryDirectory() stringByAppendingPathComponent:directoryName]
                                      isDirectory:YES];
    NSError *error = nil;
    MFAssert([NSFileManager.defaultManager
        createDirectoryAtURL:directoryURL
        withIntermediateDirectories:YES
        attributes:@{NSFilePosixPermissions: @0700}
        error:&error], @"v2 migration directory must be created");
    NSString *handle = NSUUID.UUID.UUIDString;
    NSDictionary *v2 = @{
        @"schema": @2,
        @"nextCreatedOrder": @2,
        @"entries": @[@{
            @"opaqueHandle": handle,
            @"internalUsername": @"wxid_schema2",
            @"nickname": @"schema 2",
            @"avatarData": [NSData dataWithBytes:"v2" length:2],
            @"activationCount": @1,
            @"createdOrder": @1
        }]
    };
    NSData *data = [NSPropertyListSerialization
        dataWithPropertyList:v2
                      format:NSPropertyListBinaryFormat_v1_0
                     options:0
                       error:&error];
    NSURL *fileURL = [directoryURL
        URLByAppendingPathComponent:@"sessions-v2.plist"];
    MFAssert([data writeToURL:fileURL options:NSDataWritingAtomic error:&error],
        @"v2 migration fixture must write");
    MFAssert([NSFileManager.defaultManager setAttributes:
        @{NSFilePosixPermissions: @0600}
        ofItemAtPath:fileURL.path
        error:&error], @"v2 migration fixture must satisfy file permissions");
    MFQuickReplySpringBoardStore *store =
        [[MFQuickReplySpringBoardStore alloc]
            initWithDirectoryURL:directoryURL
                         fileName:@"sessions-v2.plist"];
    MFQuickReplySpringBoardRecord *record =
        [store recordForOpaqueHandle:handle];
    MFAssert(record != nil && !record.hasUnread,
        @"schema 2 records must migrate unread to false without data loss");
    MFAssert([store setUnreadState:YES forOpaqueHandle:handle error:&error],
        @"migrated records must accept current unread persistence");
    MFQuickReplySpringBoardStore *reloaded =
        [[MFQuickReplySpringBoardStore alloc]
            initWithDirectoryURL:directoryURL
                         fileName:@"sessions-v2.plist"];
    MFAssert([reloaded recordForOpaqueHandle:handle].hasUnread,
        @"the first migrated write must persist current schema unread state");
    [NSFileManager.defaultManager removeItemAtURL:directoryURL error:nil];
}

static void MFTestPlatformFilesAreIsolated(void) {
    NSString *directoryName = [NSString stringWithFormat:
        @"meiflow-platform-store-%@", NSUUID.UUID.UUIDString];
    NSURL *directoryURL = [NSURL fileURLWithPath:
        [NSTemporaryDirectory() stringByAppendingPathComponent:directoryName]
                                      isDirectory:YES];
    MFQuickReplySpringBoardStore *qq = [[MFQuickReplySpringBoardStore alloc]
        initWithDirectoryURL:directoryURL fileName:@"sessions-qq-v1.plist"];
    MFQuickReplySpringBoardStore *douyin =
        [[MFQuickReplySpringBoardStore alloc]
            initWithDirectoryURL:directoryURL
                         fileName:@"sessions-douyin-v1.plist"];
    MFAssert(qq != nil && douyin != nil &&
        ![qq.fileURL isEqual:douyin.fileURL],
        @"QQ and Douyin must own different Store files");
    NSData *avatar = [NSData dataWithBytes:"avatar" length:6];
    NSError *error = nil;
    MFQuickReplySpringBoardRecord *qqRecord = [qq
        upsertInternalUsername:@"qq|1|uid12345678|123456789"
        nickname:@"QQ session" avatarData:avatar activationCount:1
        error:&error];
    MFQuickReplySpringBoardRecord *douyinRecord = [douyin
        upsertInternalUsername:
            @"douyin|0:1:1234567890123456789|1234567890123456789"
        nickname:@"Douyin session" avatarData:avatar activationCount:1
        error:&error];
    MFAssert(qqRecord != nil && douyinRecord != nil &&
        ![qqRecord.opaqueHandle isEqualToString:douyinRecord.opaqueHandle],
        @"equal-purpose platform records must never share an opaque handle");
    MFAssert(!qqRecord.avatarVerified && !douyinRecord.avatarVerified,
        @"legacy platform writes without native provenance must fail closed");
    NSArray<MFQuickReplySpringBoardRecord *> *verifiedQQ = [qq
        upsertValues:@[@{
            @"internalUsername": @"qq|1|uid12345678|123456789",
            @"nickname": @"QQ session",
            @"avatarData": avatar,
            @"activationCount": @1,
            @"avatarVerified": @YES
        }] error:&error];
    MFAssert(verifiedQQ.count == 1 &&
        verifiedQQ.firstObject.avatarVerified,
        @"an App-native platform avatar must persist its verification");
    MFQuickReplySpringBoardStore *qqReloaded =
        [[MFQuickReplySpringBoardStore alloc]
            initWithDirectoryURL:directoryURL
                         fileName:@"sessions-qq-v1.plist"];
    MFAssert([qqReloaded recordForInternalUsername:
            @"qq|1|uid12345678|123456789"].avatarVerified,
        @"platform avatar verification must survive SpringBoard reload");
    MFAssert(qq.records.count == 1 && douyin.records.count == 1 &&
        [qq recordForOpaqueHandle:douyinRecord.opaqueHandle] == nil &&
        [douyin recordForOpaqueHandle:qqRecord.opaqueHandle] == nil,
        @"platform Store lookups must remain isolated");
    MFAssert([[MFQuickReplySpringBoardStore alloc]
        initWithDirectoryURL:directoryURL
                     fileName:@"sessions-untrusted.plist"] == nil,
        @"arbitrary Store filenames must remain rejected");
    [NSFileManager.defaultManager removeItemAtURL:directoryURL error:nil];
}

static void MFTestLegacyPlatformAvatarMigratesUnverified(void) {
    NSString *directoryName = [NSString stringWithFormat:
        @"meiflow-platform-avatar-migration-%@", NSUUID.UUID.UUIDString];
    NSURL *directoryURL = [NSURL fileURLWithPath:
        [NSTemporaryDirectory() stringByAppendingPathComponent:directoryName]
                                      isDirectory:YES];
    NSError *error = nil;
    MFAssert([NSFileManager.defaultManager
        createDirectoryAtURL:directoryURL
        withIntermediateDirectories:YES
        attributes:@{NSFilePosixPermissions: @0700}
        error:&error], @"platform migration directory must be created");
    NSString *handle = NSUUID.UUID.UUIDString;
    NSDictionary *legacy = @{
        @"schema": @3,
        @"nextCreatedOrder": @2,
        @"entries": @[@{
            @"opaqueHandle": handle,
            @"internalUsername": @"qq|1|uid12345678|123456789",
            @"nickname": @"legacy QQ",
            @"avatarData": [NSData dataWithBytes:"legacy" length:6],
            @"activationCount": @7,
            @"createdOrder": @1,
            @"hasUnread": @NO
        }]
    };
    NSData *data = [NSPropertyListSerialization
        dataWithPropertyList:legacy
                      format:NSPropertyListBinaryFormat_v1_0
                     options:0
                       error:&error];
    NSURL *fileURL = [directoryURL
        URLByAppendingPathComponent:@"sessions-qq-v1.plist"];
    MFAssert([data writeToURL:fileURL options:NSDataWritingAtomic error:&error],
        @"legacy platform store fixture must write");
    MFAssert([NSFileManager.defaultManager setAttributes:
        @{NSFilePosixPermissions: @0600}
        ofItemAtPath:fileURL.path error:&error],
        @"legacy platform store fixture must satisfy permissions");
    MFQuickReplySpringBoardStore *store =
        [[MFQuickReplySpringBoardStore alloc]
            initWithDirectoryURL:directoryURL
                         fileName:@"sessions-qq-v1.plist"];
    MFQuickReplySpringBoardRecord *record =
        [store recordForOpaqueHandle:handle];
    MFAssert(record != nil && !record.avatarVerified &&
        record.activationCount == 7,
        @"legacy platform avatars must become unverified without losing stable state");
    [NSFileManager.defaultManager removeItemAtURL:directoryURL error:nil];
}

int main(void) {
    @autoreleasepool {
        MFTestEmptyV2StableHandleAndNoV1Migration();
        MFTestSchema2MigratesUnreadToFalse();
        MFTestPlatformFilesAreIsolated();
        MFTestLegacyPlatformAvatarMigratesUnverified();
        NSLog(@"MFQuickReplySpringBoardStoreTests passed");
    }
    return 0;
}
