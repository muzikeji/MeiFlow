#!/bin/sh
# MFTaskPersistSuspendSnapshot (B25): one window close or protected refresh
# must leave SpringBoard at most one new suspend snapshot. Saving a second
# snapshot under a fresh snapshot context (saveSnapshotForSceneHandle:context:)
# accumulated a 12 MB IOSurface per call that SpringBoard never released
# (device, 2026-10-19: 8 full-screen surfaces after 4 open/close cycles).
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-task-snapshot.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT/SmallWindow/Scene/MFSceneTaskLifecycleBridge.m" "$MF_TMP/slice.m" <<'PY'
import re,sys
src=open(sys.argv[1],encoding='utf-8').read()
def function(name):
    m=re.search(r'^static [^\n]*\b'+re.escape(name)+r'\([^)]*\)\s*\{', src, re.M)
    if not m: raise SystemExit("missing "+name)
    i=m.end(); depth=1
    while depth: 
        c=src[i]; depth+= (c=='{') - (c=='}'); i+=1
    return src[m.start():i]+"\n"
names=['MFTaskInstanceMethod','MFTaskMethodTypes','MFTaskObjectGetterMethod','MFTaskOneObjectVoidMethod',
       'MFTaskOneBoolVoidMethod','MFTaskTwoObjectVoidMethod','MFTaskPersistSuspendSnapshot']
open(sys.argv[2],'w').write('\n'.join(function(n) for n in names))
PY
cat > "$MF_TMP/test.m" <<'EOM'
#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import "Runtime/MFLiveObjects.h"
#import "Runtime/MFPrivateABI.h"
#include <assert.h>
#define NSLog(...) ((void)0)
static NSUInteger contexts, snapshots, contextSaves, appSuspendSaves, handleSuspendSaves, foregroundFlags;
static id lastSnapshot;
@interface MFFakePresenter : NSObject @end
@implementation MFFakePresenter
- (id)newSnapshotContext { contexts++; return [NSObject new]; }
- (id)newSnapshot { snapshots++; lastSnapshot = [NSObject new]; return lastSnapshot; }
@end
@interface MFFakeHandle : NSObject @end
@implementation MFFakeHandle
- (void)setHasMainSceneBeenForegroundAtLeastOnce:(BOOL)flag { (void)flag; foregroundFlags++; }
- (void)saveSuspendSnapshot:(id)snapshot { (void)snapshot; handleSuspendSaves++; }
@end
@interface MFFakeApplication : NSObject @end
@implementation MFFakeApplication
- (void)saveSnapshotForSceneHandle:(id)handle context:(id)context completion:(id)completion { (void)handle;(void)context;(void)completion; contextSaves++; }
- (void)saveSuspendSnapshot:(id)snapshot forSceneHandle:(id)handle { (void)snapshot;(void)handle; appSuspendSaves++; }
@end
@interface MFFakeApplicationWithoutSuspendSave : NSObject @end
@implementation MFFakeApplicationWithoutSuspendSave
- (void)saveSnapshotForSceneHandle:(id)handle context:(id)context completion:(id)completion { (void)handle;(void)context;(void)completion; contextSaves++; }
@end
#include "slice.m"
int main(void) { @autoreleasepool {
    MFFakePresenter *presenter = [MFFakePresenter new]; MFFakeHandle *handle = [MFFakeHandle new];
    NSDictionary *result = MFTaskPersistSuspendSnapshot(presenter, handle, [MFFakeApplication new]);
    assert([result[@"route"] isEqualToString:@"SBApplication-saveSuspendSnapshot-forSceneHandle"]);
    assert(foregroundFlags == 1 && snapshots == 1 && appSuspendSaves == 1 && handleSuspendSaves == 0);
    assert(contextSaves == 0 && contexts == 0 &&
           "one persist must save exactly one snapshot: no second snapshot under a fresh context");
    assert(result[@"contextCreated"] == nil && result[@"contextSaveAttempted"] == nil &&
           "the report no longer carries the removed context route");
    assert([result[@"snapshotCreated"] isEqual:@YES] && [result[@"applicationSuspendSaveSucceeded"] isEqual:@YES]);
    // 441 (B25): the snapshot object is tracked weakly so a retained one shows up after close.
    @autoreleasepool { assert([MFLiveSystemObjectCounts()[@"suspendSnapshot:NSObject"] isEqual:@1] && "the live snapshot is tracked"); }
    lastSnapshot = nil;
    @autoreleasepool { assert(MFLiveSystemObjectCounts().count == 0 && "a released snapshot leaves the table"); }
    // Without the application-level save, the handle-level save is the single fallback.
    result = MFTaskPersistSuspendSnapshot(presenter, handle, [MFFakeApplicationWithoutSuspendSave new]);
    assert([result[@"route"] isEqualToString:@"sceneHandle-saveSuspendSnapshot"]);
    assert(snapshots == 2 && handleSuspendSaves == 1 && contextSaves == 0);
    // A persist is still a probe-and-report when nothing is available.
    result = MFTaskPersistSuspendSnapshot([NSObject new], [NSObject new], [NSObject new]);
    assert([result[@"route"] isEqualToString:@"unavailable"] && snapshots == 2);
    puts("PASS task snapshot persist: one suspend snapshot per persist, no context-keyed duplicate, handle fallback, unavailable probe, snapshot tracked weakly");
}}
EOM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-function -DMF_LIVE_OBJECTS_TESTING=1 -framework Foundation -I "$MF_ROOT" -I "$MF_TMP" "$MF_TMP/test.m" "$MF_ROOT/Runtime/MFLiveObjects.m" -o "$MF_TMP/test"
"$MF_TMP/test"
