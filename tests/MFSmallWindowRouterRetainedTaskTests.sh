#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-router-retained.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
root, out = map(Path, sys.argv[1:])
source = (root / 'SmallWindow/Service/MFSmallWindowRouter.m').read_text()
start = source.index('- (nullable id)retainedBackgroundTaskForBundleIdentifier:')
commands = source[start:source.index('\n- (NSDictionary<NSString *, id> *)diagnosticSnapshot', start)]
out.write_text(r'''#import <Foundation/Foundation.h>
#include <assert.h>
@interface MFSmallWindowRouter : NSObject
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *retainedBackgroundTasks;
- (nullable id)retainedBackgroundTaskForBundleIdentifier:(NSString *)bundleIdentifier;
- (void)setRetainedBackgroundTask:(nullable id)task forBundleIdentifier:(NSString *)bundleIdentifier;
- (void)removeRetainedBackgroundTaskForBundleIdentifier:(NSString *)bundleIdentifier;
- (BOOL)removeRetainedBackgroundTask:(nullable id)task forBundleIdentifier:(NSString *)bundleIdentifier;
- (NSUInteger)retainedBackgroundTaskCount;
@end
@implementation MFSmallWindowRouter
''' + commands + r'''
@end

int main(void) {
    @autoreleasepool {
        MFSmallWindowRouter *router = [MFSmallWindowRouter new];
        router.retainedBackgroundTasks = [NSMutableDictionary dictionary];
        NSObject *closed = [NSObject new], *newer = [NSObject new], *other = [NSObject new];
        [router setRetainedBackgroundTask:closed forBundleIdentifier:@"wx"];
        [router setRetainedBackgroundTask:other forBundleIdentifier:@"qq"];
        [router setRetainedBackgroundTask:newer forBundleIdentifier:@"wx"];
        assert(![router removeRetainedBackgroundTask:closed forBundleIdentifier:@"wx"] &&
               [router retainedBackgroundTaskForBundleIdentifier:@"wx"] == newer &&
               "a cleanup that expects an older task must not remove the one retained after it");
        assert(![router removeRetainedBackgroundTask:nil forBundleIdentifier:@"wx"] &&
               ![router removeRetainedBackgroundTask:newer forBundleIdentifier:@"qq"] &&
               ![router removeRetainedBackgroundTask:newer forBundleIdentifier:@"missing"] &&
               router.retainedBackgroundTaskCount == 2 && "no task, another bundle's task or an unknown bundle removes nothing");
        assert([router removeRetainedBackgroundTask:newer forBundleIdentifier:@"wx"] &&
               [router retainedBackgroundTaskForBundleIdentifier:@"wx"] == nil &&
               [router retainedBackgroundTaskForBundleIdentifier:@"qq"] == other && "the expected task is removed, alone");
        assert(![router removeRetainedBackgroundTask:newer forBundleIdentifier:@"wx"] && "removing it twice is a no-op");
        [router removeRetainedBackgroundTaskForBundleIdentifier:@"qq"];
        [router setRetainedBackgroundTask:nil forBundleIdentifier:@"wx"];
        assert(router.retainedBackgroundTaskCount == 0);
        puts("PASS router retained tasks: instance-checked removal keeps a newer task, removes only the expected one; unconditional removal unchanged");
    }
    return 0;
}
''')
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
