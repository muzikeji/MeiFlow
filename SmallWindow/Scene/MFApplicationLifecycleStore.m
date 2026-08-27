#import "MFApplicationLifecycleStore.h"

@implementation MFApplicationLifecycleRecord

- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier {
    self = [super init];
    if (self != nil) {
        _bundleIdentifier = [bundleIdentifier copy];
        _lastUsedAt = [NSDate date];
    }
    return self;
}

@end

@interface MFApplicationLifecycleStore ()

@property (nonatomic, assign, readwrite) NSUInteger capacity;
@property (nonatomic, strong) NSMutableDictionary<NSString *,
    MFApplicationLifecycleRecord *> *records;
@property (nonatomic, strong) NSMutableArray<NSString *> *leastRecentFirst;

@end


@implementation MFApplicationLifecycleStore

- (instancetype)initWithCapacity:(NSUInteger)capacity {
    self = [super init];
    if (self != nil) {
        _capacity = MAX((NSUInteger)1, capacity);
        _records = [NSMutableDictionary dictionary];
        _leastRecentFirst = [NSMutableArray array];
    }
    return self;
}

- (MFApplicationLifecycleRecord *)recordForBundleIdentifier:
        (NSString *)bundleIdentifier {
    if (bundleIdentifier.length == 0) {
        return nil;
    }
    MFApplicationLifecycleRecord *record = self.records[bundleIdentifier];
    if (record != nil) {
        record.lastUsedAt = [NSDate date];
        [self.leastRecentFirst removeObject:bundleIdentifier];
        [self.leastRecentFirst addObject:bundleIdentifier];
    }
    return record;
}

- (void)setRecord:(MFApplicationLifecycleRecord *)record {
    if (record.bundleIdentifier.length == 0) {
        return;
    }
    record.lastUsedAt = [NSDate date];
    self.records[record.bundleIdentifier] = record;
    [self.leastRecentFirst removeObject:record.bundleIdentifier];
    [self.leastRecentFirst addObject:record.bundleIdentifier];
    while (self.leastRecentFirst.count > self.capacity) {
        NSString *evictedBundleIdentifier = self.leastRecentFirst.firstObject;
        if (evictedBundleIdentifier == nil) {
            break;
        }
        [self.leastRecentFirst removeObjectAtIndex:0];
        [self.records removeObjectForKey:evictedBundleIdentifier];
    }
}

- (void)removeRecordForBundleIdentifier:(NSString *)bundleIdentifier {
    if (bundleIdentifier.length == 0) {
        return;
    }
    [self.records removeObjectForKey:bundleIdentifier];
    [self.leastRecentFirst removeObject:bundleIdentifier];
}

- (NSArray<NSDictionary<NSString *, id> *> *)diagnosticSnapshot {
    NSMutableArray<NSDictionary<NSString *, id> *> *snapshot =
        [NSMutableArray array];
    for (NSString *bundleIdentifier in self.leastRecentFirst) {
        MFApplicationLifecycleRecord *record = self.records[bundleIdentifier];
        if (record == nil) {
            continue;
        }
        [snapshot addObject:@{
            @"bundleIdentifier": record.bundleIdentifier,
            @"sceneIdentifier": record.sceneIdentifier ?: @"",
            @"hasApplication": @(record.application != nil),
            @"hasSceneEntity": @(record.sceneEntity != nil),
            @"hasSceneHandle": @(record.sceneHandle != nil),
            @"lastUsedAt": record.lastUsedAt ?: [NSDate dateWithTimeIntervalSince1970:0]
        }];
    }
    return [snapshot copy];
}

@end
