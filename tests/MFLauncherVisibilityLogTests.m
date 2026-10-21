#import <Foundation/Foundation.h>
#import "SmallWindow/Interaction/MFLauncherVisibilityLog.h"
#include <assert.h>
int main(void) { @autoreleasepool {
    // Trimming keeps order, drops the oldest past the limit, ignores junk.
    NSArray *trimmed = MFLauncherVisibilityLogTrimmed(@[@{@"n":@1}, @"junk", @{@"n":@2}], @{@"n":@3}, 2);
    assert(trimmed.count == 2 && [trimmed[0][@"n"] intValue] == 2 && [trimmed[1][@"n"] intValue] == 3);
    assert(MFLauncherVisibilityLogTrimmed(nil, @{@"n":@1}, 5).count == 1);
    assert(MFLauncherVisibilityLogTrimmed(@[@{@"n":@1}], @{@"n":@2}, 0).count == 0);
    // Appending to a file stamps "at", persists atomically and honours the limit.
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:
        [NSString stringWithFormat:@"mf-launcher-visibility-%@.plist", NSUUID.UUID.UUIDString]];
    for (NSUInteger i = 0; i < MFLauncherVisibilityLogLimit + 5; i++) {
        assert(MFLauncherVisibilityLogAppendToPath(path, @{@"kind":@"orb-decision", @"showPanda":@(i % 2 == 0), @"i":@(i)}));
    }
    NSArray *stored = [NSArray arrayWithContentsOfFile:path];
    assert(stored.count == MFLauncherVisibilityLogLimit);
    assert([stored.firstObject[@"i"] unsignedIntegerValue] == 5 && [stored.lastObject[@"i"] unsignedIntegerValue] == MFLauncherVisibilityLogLimit + 4);
    assert([stored.lastObject[@"at"] isKindOfClass:NSDate.class]);
    assert(!MFLauncherVisibilityLogAppendToPath(@"", @{@"kind":@"x"}) && "an empty path is rejected");
    assert([MFLauncherVisibilityLogPath hasSuffix:@"com.xcode.meiflow.launcher-visibility.plist"]);
    [NSFileManager.defaultManager removeItemAtPath:path error:nil];
    puts("PASS launcher visibility log: ordered trim with limit, stamped atomic append, bounded file, path under com.xcode.meiflow.*");
} return 0; }
