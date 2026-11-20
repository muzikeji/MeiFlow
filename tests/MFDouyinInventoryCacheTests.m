#import "../QuickReply/App/MFDouyinInventoryCache.h"

#import <Foundation/Foundation.h>
#include <sys/stat.h>

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr, "MFDouyinInventoryCache test failed: %s\n", message.UTF8String);
        exit(1);
    }
}

static NSDictionary *MFItem(NSString *shortID) {
    return @{@"conversationID": [@"0:1:1001:" stringByAppendingString:shortID], @"shortID": shortID,
             @"conversationType": @1, @"transferType": @0, @"modelType": @1, @"serviceType": @0,
             @"transferTypeKnown": @YES, @"hasUnread": @NO, @"nickname": [@"name-" stringByAppendingString:shortID],
             @"avatarData": [@"avatar" dataUsingEncoding:NSUTF8StringEncoding]};
}

int main(void) {
    @autoreleasepool {
        NSURL *directory = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:
            [@"mf-douyin-cache-" stringByAppendingString:NSUUID.UUID.UUIDString]] isDirectory:YES];
        [NSFileManager.defaultManager createDirectoryAtURL:directory withIntermediateDirectories:YES
                                                attributes:@{NSFilePosixPermissions: @0700} error:nil];
        NSURL *file = [directory URLByAppendingPathComponent:@"douyin-inventory-v1.plist"];
        NSString *keyID = NSUUID.UUID.UUIDString;

        MFAssert(MFDouyinInventoryCacheLoad(directory, keyID).count == 0, @"no file, no items");
        NSArray *items = @[MFItem(@"7300000000000000001"), MFItem(@"7300000000000000002")];
        MFAssert(MFDouyinInventoryCacheSave(directory, keyID, items, NULL), @"the list is saved");
        struct stat status = {0};
        lstat(file.path.fileSystemRepresentation, &status);
        MFAssert((status.st_mode & 0777) == 0600, @"the file is 0600");
        NSArray *loaded = MFDouyinInventoryCacheLoad(directory, keyID);
        MFAssert([loaded isEqualToArray:items], @"the list comes back in order, unchanged");
        MFAssert(MFDouyinInventoryCacheLoad(directory, NSUUID.UUID.UUIDString).count == 0,
                 @"another pseudonym key (a reset) ignores the list");

        // Bad items are dropped one by one; the rest survive.
        NSMutableDictionary *pipe = [MFItem(@"bad") mutableCopy]; pipe[@"shortID"] = @"a|b";
        NSMutableDictionary *boolAsNumber = [MFItem(@"bad2") mutableCopy]; boolAsNumber[@"hasUnread"] = @1;
        NSMutableDictionary *bigAvatar = [MFItem(@"bad3") mutableCopy];
        bigAvatar[@"avatarData"] = [NSMutableData dataWithLength:33 * 1024];
        NSMutableDictionary *noAvatar = [MFItem(@"7300000000000000003") mutableCopy];
        noAvatar[@"avatarData"] = [NSData data];
        NSArray *mixed = @[pipe, boolAsNumber, bigAvatar, items[0], items[0], noAvatar, (id)@"junk"];
        MFAssert(MFDouyinInventoryCacheSave(directory, keyID, mixed, NULL),
                 @"a mixed list is saved");
        loaded = MFDouyinInventoryCacheLoad(directory, keyID);
        MFAssert(loaded.count == 2 && [loaded[0] isEqual:items[0]] && [loaded[1][@"avatarData"] length] == 0,
                 @"invalid and duplicate items are dropped, an empty avatar is kept");

        // Which image the avatar is: kept when valid, so a changed avatar is
        // noticed after a restart; anything else is dropped, the item stays.
        NSMutableDictionary *sourced = [MFItem(@"7300000000000000004") mutableCopy];
        sourced[@"avatarSourceKey"] = @"first.jpeg";
        NSMutableDictionary *emptySource = [MFItem(@"7300000000000000005") mutableCopy];
        emptySource[@"avatarSourceKey"] = @"";
        NSMutableDictionary *longSource = [MFItem(@"7300000000000000006") mutableCopy];
        longSource[@"avatarSourceKey"] = [@"" stringByPaddingToLength:257 withString:@"a" startingAtIndex:0];
        NSMutableDictionary *numberSource = [MFItem(@"7300000000000000007") mutableCopy];
        numberSource[@"avatarSourceKey"] = @7;
        MFAssert(MFDouyinInventoryCacheSave(directory, keyID, @[sourced, emptySource, longSource, numberSource], NULL),
                 @"a list with avatar sources is saved");
        loaded = MFDouyinInventoryCacheLoad(directory, keyID);
        MFAssert(loaded.count == 4 && [loaded[0] isEqual:sourced] &&
                 loaded[1][@"avatarSourceKey"] == nil && loaded[2][@"avatarSourceKey"] == nil &&
                 loaded[3][@"avatarSourceKey"] == nil && [loaded[3][@"avatarData"] length] > 0,
                 @"a valid avatar source is kept; an invalid one is dropped without losing the item");

        // Bounded size; a wider file mode is not trusted.
        NSMutableArray *many = [NSMutableArray array];
        for (NSUInteger index = 0; index < 600; index += 1) {
            [many addObject:MFItem([NSString stringWithFormat:@"%019lu", (unsigned long)index])];
        }
        MFAssert(MFDouyinInventoryCacheSave(directory, keyID, many, NULL) &&
                     MFDouyinInventoryCacheLoad(directory, keyID).count == MFDouyinInventoryCacheMaximumItems,
                 @"at most the maximum number of conversations");
        chmod(file.path.fileSystemRepresentation, 0644);
        MFAssert(MFDouyinInventoryCacheLoad(directory, keyID).count == 0, @"a file with a wider mode is ignored");
        [@"garbage" writeToURL:file atomically:NO encoding:NSUTF8StringEncoding error:nil];
        chmod(file.path.fileSystemRepresentation, 0600);
        MFAssert(MFDouyinInventoryCacheLoad(directory, keyID).count == 0, @"a malformed file is ignored");

        [NSFileManager.defaultManager removeItemAtURL:directory error:nil];
        puts("MFDouyinInventoryCache tests passed");
    }
    return 0;
}
