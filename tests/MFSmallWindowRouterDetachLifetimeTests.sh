#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-router-detach.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
root, out = map(Path, sys.argv[1:])
source = (root / 'SmallWindow/Service/MFSmallWindowRouter.m').read_text()
start = source.index('- (BOOL)detachWorker:')
method = source[start:source.index('\n- (BOOL)registerWorker:', start)]
out.write_text(r'''#import <Foundation/Foundation.h>
#include <assert.h>
@class MFSmallWindowWorker;
@interface MFSmallWindowBundleSession : NSObject
@property (nonatomic, strong) MFSmallWindowWorker *worker;
@end
@implementation MFSmallWindowBundleSession @end
@interface MFSmallWindowWorker : NSObject
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, strong) MFSmallWindowBundleSession *bundleSession;
- (void)bindBundleSession:(MFSmallWindowBundleSession *)session;
@end
@implementation MFSmallWindowWorker
- (void)bindBundleSession:(MFSmallWindowBundleSession *)session { self.bundleSession = session; }
@end
@interface MFSmallWindowRouter : NSObject
@property (nonatomic, strong) NSMutableDictionary<NSString *, MFSmallWindowWorker *> *workersByBundle;
- (BOOL)detachWorker:(MFSmallWindowWorker *)worker;
@end
@implementation MFSmallWindowRouter
''' + method + r'''
@end

static BOOL MFTestPairSurvivesDetach(NSString *mode) {
    __attribute__((objc_precise_lifetime)) MFSmallWindowRouter *router = [MFSmallWindowRouter new];
    router.workersByBundle = [NSMutableDictionary dictionary];
    __weak MFSmallWindowWorker *observedWorker = nil;
    __weak MFSmallWindowBundleSession *observedSession = nil;
    @autoreleasepool {
        MFSmallWindowWorker *worker = [MFSmallWindowWorker new];
        MFSmallWindowBundleSession *session = [MFSmallWindowBundleSession new];
        worker.bundleIdentifier = @"test.bundle";
        worker.bundleSession = session;
        session.worker = worker;
        router.workersByBundle[worker.bundleIdentifier] = worker;
        observedWorker = worker;
        observedSession = session;
        assert([router detachWorker:worker]);
        assert(observedWorker.bundleSession == session && "the pair stays bound through the current turn");
        if ([mode isEqualToString:@"router-released"]) {
            router = nil;
        } else if ([mode isEqualToString:@"same-worker-registered-again"]) {
            router.workersByBundle[worker.bundleIdentifier] = worker;
        } else if ([mode isEqualToString:@"replaced-by-new-worker"]) {
            MFSmallWindowWorker *replacement = [MFSmallWindowWorker new];
            replacement.bundleIdentifier = worker.bundleIdentifier;
            router.workersByBundle[worker.bundleIdentifier] = replacement;
        } else {
            assert([mode isEqualToString:@"router-alive"]);
        }
    }
    __block BOOL drained = NO;
    dispatch_async(dispatch_get_main_queue(), ^{ drained = YES; });
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:2.0];
    while (!drained && deadline.timeIntervalSinceNow > 0) {
        @autoreleasepool { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]]; }
    }
    assert(drained);
    BOOL survives;
    @autoreleasepool { survives = observedWorker != nil && observedSession != nil; }
    if ([mode isEqualToString:@"same-worker-registered-again"]) {
        assert(router.workersByBundle[@"test.bundle"].bundleSession != nil && "a Worker registered again keeps its session");
        [router.workersByBundle[@"test.bundle"] bindBundleSession:nil];
    }
    return survives;
}

int main(void) {
    @autoreleasepool {
        assert(!MFTestPairSurvivesDetach(@"router-alive"));
        assert(MFTestPairSurvivesDetach(@"same-worker-registered-again"));
        assert(!MFTestPairSurvivesDetach(@"replaced-by-new-worker"));
        assert(!MFTestPairSurvivesDetach(@"router-released") &&
               "a Router released before the turn ends must still break the Worker / session cycle");
        puts("PASS router detach lifetime: unbound after the turn, kept when registered again, released when replaced or when the Router is gone");
    }
    return 0;
}
''')
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
