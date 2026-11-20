#import "MFDouyinInventoryCache.h"

#include <sys/stat.h>

NSUInteger const MFDouyinInventoryCacheMaximumItems = 512;
static NSString * const MFDouyinInventoryCacheFileName = @"douyin-inventory-v1.plist";
static NSUInteger const MFDouyinInventoryCacheAvatarLimit = 32 * 1024;

static BOOL MFDouyinCacheString(id value, NSUInteger maximum, BOOL allowEmpty) {
    return [value isKindOfClass:NSString.class] &&
        ([(NSString *)value length] > 0 || allowEmpty) && [(NSString *)value length] <= maximum &&
        [(NSString *)value rangeOfString:@"|"].location == NSNotFound &&
        [(NSString *)value rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location == NSNotFound;
}

static BOOL MFDouyinCacheNumber(id value) {
    return [value isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)value) != CFBooleanGetTypeID();
}

static BOOL MFDouyinCacheBoolean(id value) {
    return [value isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID();
}

// The item as stored, with exactly the documented keys, or nil.
static NSDictionary<NSString *, id> *MFDouyinCacheNormalizedItem(id candidate) {
    NSDictionary *item = [candidate isKindOfClass:NSDictionary.class] ? candidate : nil;
    id avatar = item[@"avatarData"];
    if (!MFDouyinCacheString(item[@"conversationID"], 128, NO) ||
        !MFDouyinCacheString(item[@"shortID"], 128, NO) ||
        !MFDouyinCacheNumber(item[@"conversationType"]) || !MFDouyinCacheNumber(item[@"transferType"]) ||
        !MFDouyinCacheNumber(item[@"modelType"]) || !MFDouyinCacheNumber(item[@"serviceType"]) ||
        !MFDouyinCacheBoolean(item[@"transferTypeKnown"]) || !MFDouyinCacheBoolean(item[@"hasUnread"]) ||
        ![item[@"nickname"] isKindOfClass:NSString.class] || [item[@"nickname"] length] > 256 ||
        ![avatar isKindOfClass:NSData.class] || [(NSData *)avatar length] > MFDouyinInventoryCacheAvatarLimit) {
        return nil;
    }
    NSMutableDictionary<NSString *, id> *normalized = [@{
        @"conversationID": item[@"conversationID"], @"shortID": item[@"shortID"],
        @"conversationType": item[@"conversationType"], @"transferType": item[@"transferType"],
        @"modelType": item[@"modelType"], @"serviceType": item[@"serviceType"],
        @"transferTypeKnown": item[@"transferTypeKnown"], @"hasUnread": item[@"hasUnread"],
        @"nickname": item[@"nickname"], @"avatarData": avatar,
    } mutableCopy];
    // Optional: files written before the source was kept have none.
    if (MFDouyinCacheString(item[@"avatarSourceKey"], 256, NO)) {
        normalized[@"avatarSourceKey"] = item[@"avatarSourceKey"];
    }
    return [normalized copy];
}

static NSArray<NSDictionary<NSString *, id> *> *MFDouyinCacheNormalizedItems(NSArray *candidates) {
    NSMutableArray *items = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (id candidate in [candidates isKindOfClass:NSArray.class] ? candidates : @[]) {
        if (items.count >= MFDouyinInventoryCacheMaximumItems) break;
        NSDictionary *item = MFDouyinCacheNormalizedItem(candidate);
        NSString *identity = item == nil ? nil :
            [NSString stringWithFormat:@"%@|%@", item[@"conversationID"], item[@"shortID"]];
        if (identity == nil || [seen containsObject:identity]) continue;
        [seen addObject:identity];
        [items addObject:item];
    }
    return [items copy];
}

NSArray<NSDictionary<NSString *, id> *> *MFDouyinInventoryCacheLoad(NSURL *directoryURL, NSString *keyID) {
    if (!directoryURL.isFileURL || [[NSUUID alloc] initWithUUIDString:keyID] == nil) return @[];
    NSURL *url = [directoryURL URLByAppendingPathComponent:MFDouyinInventoryCacheFileName];
    struct stat status = {0};
    if (lstat(url.path.fileSystemRepresentation, &status) != 0 || !S_ISREG(status.st_mode) ||
        (status.st_mode & 0777) != 0600 || status.st_size > 24 * 1024 * 1024) {
        return @[];
    }
    NSData *data = [NSData dataWithContentsOfURL:url options:0 error:nil];
    NSDictionary *root = data == nil ? nil :
        [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:nil];
    if (![root isKindOfClass:NSDictionary.class] || ![root[@"version"] isEqual:@1] ||
        ![root[@"keyID"] isEqual:keyID]) {
        return @[];
    }
    return MFDouyinCacheNormalizedItems(root[@"items"]);
}

BOOL MFDouyinInventoryCacheSave(NSURL *directoryURL, NSString *keyID,
                                NSArray<NSDictionary<NSString *, id> *> *items, NSError **error) {
    if (!directoryURL.isFileURL || [[NSUUID alloc] initWithUUIDString:keyID] == nil) return NO;
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:@{
        @"version": @1, @"keyID": keyID, @"items": MFDouyinCacheNormalizedItems(items)
    } format:NSPropertyListBinaryFormat_v1_0 options:0 error:error];
    NSURL *url = [directoryURL URLByAppendingPathComponent:MFDouyinInventoryCacheFileName];
    struct stat status = {0};
    BOOL pathSafe = lstat(url.path.fileSystemRepresentation, &status) != 0 || S_ISREG(status.st_mode);
    if (data == nil || !pathSafe ||
        ![data writeToURL:url options:(NSDataWritingAtomic |
            NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication) error:error] ||
        ![NSFileManager.defaultManager setAttributes:@{NSFilePosixPermissions: @0600}
                                        ofItemAtPath:url.path error:error]) {
        return NO;
    }
    [url setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
    return YES;
}

NSURL *MFDouyinInventoryCacheDefaultDirectory(void) {
    NSURL *support = [NSFileManager.defaultManager URLForDirectory:NSApplicationSupportDirectory
                                                          inDomain:NSUserDomainMask
                                                 appropriateForURL:nil create:NO error:nil];
    return [support URLByAppendingPathComponent:@"MeiFlowQuickReplyIdentity" isDirectory:YES];
}
