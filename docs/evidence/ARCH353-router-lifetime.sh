#!/bin/sh
# Audit witness, NOT a product pass test. Exit 0 includes reproducing the
# conditional Router-gone retention in the unmodified production method.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
TMP=$(mktemp -d /private/tmp/mf-arch353-router.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
python3 - "$ROOT" "$TMP/witness.m" <<'PY'
from pathlib import Path
import sys
root,out=map(Path,sys.argv[1:])
s=(root/'SmallWindow/Service/MFSmallWindowRouter.m').read_text()
a=s.index('- (BOOL)detachWorker:'); b=s.index('\n- (BOOL)registerWorker:',a)
method=s[a:b]
out.write_text(r'''#import <Foundation/Foundation.h>
#include <assert.h>
@class Facade;
@interface MFSmallWindowWorker:NSObject
@property(copy) NSString *bundleIdentifier;
@property(strong) id serviceFacade;
- (void)bindServiceFacade:(id)value;
@end
@implementation MFSmallWindowWorker
- (void)bindServiceFacade:(id)value { self.serviceFacade=value; }
@end
@interface Facade:NSObject
@property(strong) MFSmallWindowWorker *worker;
@end
@implementation Facade @end
@interface MFSmallWindowRouter:NSObject
@property(strong) NSMutableDictionary *workersByBundle;
- (BOOL)detachWorker:(MFSmallWindowWorker *)worker;
@end
@implementation MFSmallWindowRouter
'''+method+r'''
@end
int main(int argc,const char **argv) { @autoreleasepool {
    assert(argc==2);
    NSString *mode=@(argv[1]);
    __attribute__((objc_precise_lifetime)) MFSmallWindowRouter *router=[MFSmallWindowRouter new];
    router.workersByBundle=[NSMutableDictionary new];
    __weak MFSmallWindowWorker *observedWorker;
    __weak Facade *observedFacade;
    @autoreleasepool {
        MFSmallWindowWorker *worker=[MFSmallWindowWorker new];
        Facade *facade=[Facade new]; worker.bundleIdentifier=@"test.bundle";
        worker.serviceFacade=facade; facade.worker=worker;
        router.workersByBundle[worker.bundleIdentifier]=worker;
        observedWorker=worker; observedFacade=facade;
        assert([router detachWorker:worker]);
        if ([mode isEqual:@"router-gone"]) router=nil;
        else if ([mode isEqual:@"same-reregister"]) router.workersByBundle[worker.bundleIdentifier]=worker;
        else if ([mode isEqual:@"replacement"]) {
            MFSmallWindowWorker *replacement=[MFSmallWindowWorker new];
            replacement.bundleIdentifier=worker.bundleIdentifier;
            router.workersByBundle[worker.bundleIdentifier]=replacement;
        } else assert([mode isEqual:@"normal"]);
    }
    __block BOOL drained=NO;
    dispatch_async(dispatch_get_main_queue(),^{drained=YES;});
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:1.0];
    while (!drained && deadline.timeIntervalSinceNow>0)
        @autoreleasepool { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]]; }
    assert(drained);
    BOOL retained=observedWorker!=nil && observedFacade!=nil;
    BOOL expected=[mode isEqual:@"router-gone"] || [mode isEqual:@"same-reregister"];
    assert(retained==expected);
    printf("AUDIT %s: pairRetained=%d, productionDetachMethod=1, deviceLeakClaimed=0\n",argv[1],retained);
    // Explicitly break the witness pair after the observation, not before it.
    [observedWorker bindServiceFacade:nil];
    [router.workersByBundle removeAllObjects];
    (void)router;
} return 0; }
''')
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$TMP/witness.m" -o "$TMP/witness"
for mode in normal router-gone same-reregister replacement; do "$TMP/witness" "$mode"; done
