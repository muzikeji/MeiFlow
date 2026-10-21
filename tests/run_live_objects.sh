#!/bin/sh
# MFLiveObjects: per-class live-instance counters that instrumented SpringBoard
# classes bump in allocWithZone: and dealloc, read back as a plist-safe
# dictionary for the report store and the close log. The bodies live in
# Runtime/MFLiveObjects.m (audit D21), linked once; nothing is recorded while
# DiagnosticsVerboseLogging is off, and tests that assert on the tables compile
# the unit with MF_LIVE_OBJECTS_TESTING.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-live-objects.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM

# Source shape: one implementation unit linked once, a header that only
# declares, and the 23 per-window classes still carrying the macro (B25 must
# stay locatable).
python3 - "$MF_ROOT" <<'PY'
import re, sys
from pathlib import Path
root = Path(sys.argv[1])
header = (root / 'Runtime/MFLiveObjects.h').read_text()
unit = (root / 'Runtime/MFLiveObjects.m').read_text()
make = (root / 'Makefile').read_text()
assert '__attribute__((weak' not in header, 'the header declares; the bodies live in Runtime/MFLiveObjects.m'
assert '#define MF_LIVE_OBJECTS_TRACK(ClassName)' in header, 'instrumented classes keep the tracking macro'
assert 'MFVerboseLoggingEnabled()' in unit and 'MF_LIVE_OBJECTS_TESTING' in unit, 'recording follows the verbose-logging preference, forced on for tests'
assert 'delta > 0 && !MFLiveObjectsRecording()' in unit, 'only the increment is gated; a dealloc always decrements'
assert make.count('Runtime/MFLiveObjects.m') == 1, 'the unit is linked once into the main dylib'
tracked = []
for f in sorted((root / 'SmallWindow').rglob('*.m')):
    tracked += re.findall(r'^MF_LIVE_OBJECTS_TRACK\((\w+)\)', f.read_text(), re.M)
assert len(tracked) == 23 and len(set(tracked)) == 23, f'23 per-window classes are instrumented (B25), found {len(tracked)}'
print('PASS live objects source: Runtime/MFLiveObjects.m linked once, header without weak definitions, 23 classes tracked')
PY

# Counters, with recording forced on.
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
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -DMF_LIVE_OBJECTS_TESTING=1 -framework Foundation -I "$MF_ROOT" \
    "$MF_ROOT/Runtime/MFLiveObjects.m" "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"

# The gate: built without MF_LIVE_OBJECTS_TESTING, recording follows
# DiagnosticsVerboseLogging, which is off in a test process (no
# com.xcode.meiflow domain on a development Mac; MFAppClientFlagsTests relies
# on the same). Allocations and system objects are then not recorded, and a
# dealloc of an unrecorded object leaves neither a negative nor a phantom entry.
cat > "$MF_TMP/gate.m" <<'EOM'
#import "Runtime/MFLiveObjects.h"
#import "Runtime/MFVerboseLogging.h"
#include <assert.h>
@interface Tracked : NSObject
@end
@implementation Tracked
MF_LIVE_OBJECTS_TRACK(Tracked)
@end
int main(void) { @autoreleasepool {
    assert(!MFVerboseLoggingEnabled() && "the gate test expects DiagnosticsVerboseLogging to be off in the test process");
    Tracked *a = [Tracked new];
    Tracked *b = [Tracked new];
    NSObject *plain = [NSObject new];
    MFLiveSystemObjectTrack(plain, @"suspendSnapshot");
    assert(a != nil && b != nil && MFLiveObjectCounts().count == 0 && "allocations are not recorded while verbose logging is off");
    @autoreleasepool {
        assert(MFLiveSystemObjectCounts().count == 0 && MFLiveSystemObjectDetails().count == 0 && "system objects are not recorded either");
        assert([MFLiveSystemObjectsSummary() isEqualToString:@"none"]);
    }
    a = nil;
    assert(MFLiveObjectCounts().count == 0 && [MFLiveObjectsSummary() isEqualToString:@"none"] && "a dealloc of an unrecorded object leaves no entry");
    b = nil; plain = nil;
    assert(MFLiveObjectCounts().count == 0);
    puts("PASS live objects gate: nothing recorded while DiagnosticsVerboseLogging is off; dealloc never leaves a negative or phantom entry");
}}
EOM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT" \
    "$MF_ROOT/Runtime/MFLiveObjects.m" "$MF_TMP/gate.m" -o "$MF_TMP/gate"
"$MF_TMP/gate"
