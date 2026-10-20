#!/bin/sh
# MFLiveObjects: per-class live-instance counters that instrumented SpringBoard
# classes bump in allocWithZone: and dealloc, read back as a plist-safe
# dictionary for the report store and the close log.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-live-objects.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cat > "$MF_TMP/test.m" <<'EOM'
#import "Runtime/MFLiveObjects.h"
#include <assert.h>
@interface Tracked : NSObject
@end
@implementation Tracked
MF_LIVE_OBJECTS_TRACK(Tracked)
@end
@interface Other : NSObject
@end
@interface FakeView : NSObject
@property (nonatomic, weak) FakeView *superview;
@property (nonatomic, weak) FakeView *window;
@property (nonatomic, copy) NSString *name;
@end
@implementation FakeView
@end
@implementation Other
MF_LIVE_OBJECTS_TRACK(Other)
@end
int main(void) { @autoreleasepool {
    assert(MFLiveObjectCounts().count == 0 && "nothing tracked yet");
    Tracked *a = [Tracked new];
    Tracked *b = [Tracked new];
    Other *o = [Other new];
    assert(a != nil && b != nil && o != nil);
    NSDictionary *counts = MFLiveObjectCounts();
    assert([counts[@"Tracked"] isEqual:@2] && [counts[@"Other"] isEqual:@1]);
    b = nil;
    assert([MFLiveObjectCounts()[@"Tracked"] isEqual:@1] && "dealloc decrements");
    a = nil; o = nil;
    counts = MFLiveObjectCounts();
    assert(counts[@"Tracked"] == nil && counts[@"Other"] == nil && "zero counts are omitted");
    // The dictionary is property-list safe for the report store.
    Tracked *c = [Tracked new];
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:MFLiveObjectCounts() format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    assert(data.length > 0 && c != nil);
    assert([MFLiveObjectsSummary() containsString:@"Tracked=1"] && "summary names each live class");
    c = nil;
    // Weak tracking of system objects obtained per window (441, B25): a
    // tracked object counts while alive, disappears on dealloc, and a view
    // reports its superview chain and window by KVC.
    assert(MFLiveSystemObjectCounts().count == 0 && "no system objects tracked yet");
    FakeView *window = [FakeView new]; window.name = @"FakeWindow";
    FakeView *parent = [FakeView new]; parent.name = @"Parent"; parent.superview = window; parent.window = window;
    FakeView *leaf = [FakeView new]; leaf.superview = parent; leaf.window = window;
    NSObject *plain = [NSObject new];
    MFLiveSystemObjectTrack(leaf, @"placeholderContentView");
    MFLiveSystemObjectTrack(plain, @"suspendSnapshot");
    MFLiveSystemObjectTrack(nil, @"ignored");
    // Reading the table hands out autoreleased references, as any report read
    // does in SpringBoard; they drain with the pool, so each read gets its own.
    @autoreleasepool {
        NSDictionary *system = MFLiveSystemObjectCounts();
        assert([system[@"placeholderContentView:FakeView"] isEqual:@1] && [system[@"suspendSnapshot:NSObject"] isEqual:@1]);
        NSArray *details = MFLiveSystemObjectDetails();
        assert(details.count == 2);
        assert([details[0] isEqualToString:@"placeholderContentView:FakeView window=FakeView chain=FakeView>FakeView"] && "a view lists its window and superview chain");
        assert([details[1] isEqualToString:@"suspendSnapshot:NSObject"] && "a non-view lists only role and class");
        assert([MFLiveSystemObjectsSummary() isEqualToString:@"placeholderContentView:FakeView=1 suspendSnapshot:NSObject=1"]);
        data = [NSPropertyListSerialization dataWithPropertyList:@{@"c": MFLiveSystemObjectCounts(), @"d": MFLiveSystemObjectDetails()} format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
        assert(data.length > 0 && "the system-object report is property-list safe");
    }
    plain = nil;
    @autoreleasepool {
        assert(MFLiveSystemObjectCounts()[@"suspendSnapshot:NSObject"] == nil && "a released object leaves the table");
    }
    leaf = nil;
    @autoreleasepool {
        assert(MFLiveSystemObjectCounts().count == 0 && [MFLiveSystemObjectsSummary() isEqualToString:@"none"]);
    }
    assert(parent != nil && window != nil);
    puts("PASS live objects: alloc/dealloc counters per class, zero omitted, plist-safe, summary line; weak system-object tracking with view chain details");
}}
EOM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT" "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
