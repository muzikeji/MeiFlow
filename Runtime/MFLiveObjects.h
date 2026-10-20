#pragma once
#import <Foundation/Foundation.h>

// Per-class live-instance counters for the SpringBoard objects that live for
// one small window (B25). An instrumented class bumps the counter in
// allocWithZone: and dealloc; the report store and the close log read the
// counts, so an instance that outlives its window shows up by class name.
// Diagnostic only: no behavior depends on these numbers.
//
// Header-only with weak definitions: every translation unit may include it,
// the linker keeps one copy, and an offline test that compiles a single
// instrumented class needs no extra source file.
NS_ASSUME_NONNULL_BEGIN

__attribute__((weak, noinline)) NSMutableDictionary<NSString *, NSNumber *> *MFLiveObjectTable(void) {
    static NSMutableDictionary<NSString *, NSNumber *> *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ table = [NSMutableDictionary dictionary]; });
    return table;
}

__attribute__((weak, noinline)) void MFLiveObjectAdjust(Class cls, NSInteger delta) {
    NSString *name = NSStringFromClass(cls);
    if (name.length == 0) return;
    NSMutableDictionary<NSString *, NSNumber *> *table = MFLiveObjectTable();
    @synchronized (table) {
        NSInteger next = table[name].integerValue + delta;
        if (next <= 0) [table removeObjectForKey:name];
        else table[name] = @(next);
    }
}

// Class name -> live count; classes at zero are omitted. Property-list safe.
__attribute__((weak, noinline)) NSDictionary<NSString *, NSNumber *> *MFLiveObjectCounts(void) {
    NSMutableDictionary<NSString *, NSNumber *> *table = MFLiveObjectTable();
    @synchronized (table) {
        return [table copy];
    }
}

// "ClassA=2 ClassB=1" sorted by name, or "none".
__attribute__((weak, noinline)) NSString *MFLiveObjectsSummary(void) {
    NSDictionary<NSString *, NSNumber *> *counts = MFLiveObjectCounts();
    if (counts.count == 0) return @"none";
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    for (NSString *name in [counts.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        [parts addObject:[NSString stringWithFormat:@"%@=%@", name, counts[name]]];
    }
    return [parts componentsJoinedByString:@" "];
}

// Weak references to the system objects MeiFlow obtains for one window
// (scene view controller and its views, placeholder content, presenter and
// host view, suspend snapshot, replica and still views). A reference that is
// still non-nil after the window closed names the object the system (or a
// MeiFlow owner without dealloc counting) keeps alive. Diagnostic only.
// Each entry is @[label, probe]: the probe block captures the object weakly
// and returns nil once it is gone; dead entries are pruned on every read.
__attribute__((weak, noinline)) NSMutableArray<NSArray *> *MFLiveSystemObjectEntries(void) {
    static NSMutableArray<NSArray *> *entries;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ entries = [NSMutableArray array]; });
    return entries;
}

__attribute__((weak, noinline)) void MFLiveSystemObjectTrack(id _Nullable object, NSString *role) {
    if (object == nil || role.length == 0) return;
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
__attribute__((weak, noinline)) NSArray<NSArray *> *MFLiveSystemObjectsAlive(void) {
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

// "role:Class" -> number of tracked objects still alive. Property-list safe.
__attribute__((weak, noinline)) NSDictionary<NSString *, NSNumber *> *MFLiveSystemObjectCounts(void) {
    NSMutableDictionary<NSString *, NSNumber *> *counts = [NSMutableDictionary dictionary];
    for (NSArray *pair in MFLiveSystemObjectsAlive()) {
        counts[pair[0]] = @(counts[pair[0]].integerValue + 1);
    }
    return counts;
}

// One line per alive tracked view: "role:Class window=W chain=A>B>C"; other
// objects: "role:Class". Capped at 64 lines. Reads superview/window by KVC so
// the header needs no UIKit.
__attribute__((weak, noinline)) NSArray<NSString *> *MFLiveSystemObjectDetails(void) {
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

// "role:Class=2 role:Class=1" sorted, or "none".
__attribute__((weak, noinline)) NSString *MFLiveSystemObjectsSummary(void) {
    NSDictionary<NSString *, NSNumber *> *counts = MFLiveSystemObjectCounts();
    if (counts.count == 0) return @"none";
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    for (NSString *name in [counts.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        [parts addObject:[NSString stringWithFormat:@"%@=%@", name, counts[name]]];
    }
    return [parts componentsJoinedByString:@" "];
}

#define MF_LIVE_OBJECTS_TRACK(ClassName) \
    + (instancetype)allocWithZone:(struct _NSZone *)zone { \
        MFLiveObjectAdjust(self, 1); \
        return [super allocWithZone:zone]; \
    } \
    - (void)dealloc { \
        MFLiveObjectAdjust([self class], -1); \
    }

NS_ASSUME_NONNULL_END
