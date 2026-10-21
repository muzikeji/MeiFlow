#import "MFLiveObjects.h"

// Counting follows the DiagnosticsVerboseLogging preference (cached by
// MFVerboseLogging.h, reloaded on preferences.changed): one cached BOOL per
// allocation while it is off. MF_LIVE_OBJECTS_TESTING records unconditionally
// for the offline tests that assert on the tables.
#if defined(MF_LIVE_OBJECTS_TESTING)
static BOOL MFLiveObjectsRecording(void) {
    return YES;
}
#else
#import "MFVerboseLogging.h"
static BOOL MFLiveObjectsRecording(void) {
    return MFVerboseLoggingEnabled();
}
#endif

static NSMutableDictionary<NSString *, NSNumber *> *MFLiveObjectTable(void) {
    static NSMutableDictionary<NSString *, NSNumber *> *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ table = [NSMutableDictionary dictionary]; });
    return table;
}

void MFLiveObjectAdjust(Class cls, NSInteger delta) {
    // An allocation is recorded only while verbose logging is on. A dealloc
    // always decrements: a count recorded earlier never outlives its object,
    // and one that was never recorded finds no key (the result stays absent).
    if (delta > 0 && !MFLiveObjectsRecording()) return;
    NSString *name = NSStringFromClass(cls);
    if (name.length == 0) return;
    NSMutableDictionary<NSString *, NSNumber *> *table = MFLiveObjectTable();
    @synchronized (table) {
        NSInteger next = table[name].integerValue + delta;
        if (next <= 0) [table removeObjectForKey:name];
        else table[name] = @(next);
    }
}

NSDictionary<NSString *, NSNumber *> *MFLiveObjectCounts(void) {
    NSMutableDictionary<NSString *, NSNumber *> *table = MFLiveObjectTable();
    @synchronized (table) {
        return [table copy];
    }
}

NSString *MFLiveObjectsSummary(void) {
    NSDictionary<NSString *, NSNumber *> *counts = MFLiveObjectCounts();
    if (counts.count == 0) return @"none";
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    for (NSString *name in [counts.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        [parts addObject:[NSString stringWithFormat:@"%@=%@", name, counts[name]]];
    }
    return [parts componentsJoinedByString:@" "];
}

// Each entry is @[label, probe]: the probe block captures the object weakly
// and returns nil once it is gone.
static NSMutableArray<NSArray *> *MFLiveSystemObjectEntries(void) {
    static NSMutableArray<NSArray *> *entries;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ entries = [NSMutableArray array]; });
    return entries;
}

void MFLiveSystemObjectTrack(id _Nullable object, NSString *role) {
    if (object == nil || role.length == 0 || !MFLiveObjectsRecording()) return;
    NSMutableArray<NSArray *> *entries = MFLiveSystemObjectEntries();
    NSString *label = [NSString stringWithFormat:@"%@:%@", role, NSStringFromClass([object class])];
    __weak id weakObject = object;
    id (^probe)(void) = ^id { return weakObject; };
    @synchronized (entries) {
        if (entries.count >= 512) return;
        [entries addObject:@[label, [probe copy]]];
    }
}

// Alive (label, object) pairs; prunes entries whose object is gone.
static NSArray<NSArray *> *MFLiveSystemObjectsAlive(void) {
    NSMutableArray<NSArray *> *entries = MFLiveSystemObjectEntries();
    NSMutableArray<NSArray *> *alive = [NSMutableArray array];
    @synchronized (entries) {
        NSMutableIndexSet *dead = [NSMutableIndexSet indexSet];
        [entries enumerateObjectsUsingBlock:^(NSArray *entry, NSUInteger index, __unused BOOL *stop) {
            id object = ((id (^)(void))entry[1])();
            if (object == nil) [dead addIndex:index];
            else [alive addObject:@[entry[0], object]];
        }];
        [entries removeObjectsAtIndexes:dead];
    }
    return alive;
}

NSDictionary<NSString *, NSNumber *> *MFLiveSystemObjectCounts(void) {
    NSMutableDictionary<NSString *, NSNumber *> *counts = [NSMutableDictionary dictionary];
    for (NSArray *pair in MFLiveSystemObjectsAlive()) {
        counts[pair[0]] = @(counts[pair[0]].integerValue + 1);
    }
    return counts;
}

// Reads superview/window by KVC so this unit needs no UIKit.
NSArray<NSString *> *MFLiveSystemObjectDetails(void) {
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    for (NSArray *pair in MFLiveSystemObjectsAlive()) {
        id object = pair[1];
        NSMutableString *line = [pair[0] mutableCopy];
        @try {
            if ([object respondsToSelector:NSSelectorFromString(@"superview")]) {
                NSMutableArray<NSString *> *chain = [NSMutableArray array];
                id parent = [object valueForKey:@"superview"];
                NSUInteger depth = 0;
                while (parent != nil && depth++ < 12) {
                    [chain addObject:NSStringFromClass([parent class])];
                    parent = [parent valueForKey:@"superview"];
                }
                id window = [object valueForKey:@"window"];
                [line appendFormat:@" window=%@ chain=%@", window == nil ? @"none" : NSStringFromClass([window class]),
                                   chain.count == 0 ? @"detached" : [chain componentsJoinedByString:@">"]];
            }
        } @catch (__unused NSException *exception) {
            [line appendString:@" chain=unreadable"];
        }
        [lines addObject:line];
        if (lines.count >= 64) break;
    }
    return [lines sortedArrayUsingSelector:@selector(compare:)];
}

NSString *MFLiveSystemObjectsSummary(void) {
    NSDictionary<NSString *, NSNumber *> *counts = MFLiveSystemObjectCounts();
    if (counts.count == 0) return @"none";
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    for (NSString *name in [counts.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        [parts addObject:[NSString stringWithFormat:@"%@=%@", name, counts[name]]];
    }
    return [parts componentsJoinedByString:@" "];
}
