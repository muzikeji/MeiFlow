#import "MFLauncherVisibilityLog.h"

NSString * const MFLauncherVisibilityLogPath =
    @"/var/mobile/Library/Preferences/com.xcode.meiflow.launcher-visibility.plist";
NSUInteger const MFLauncherVisibilityLogLimit = 120;

NSArray<NSDictionary<NSString *, id> *> *MFLauncherVisibilityLogTrimmed(
    NSArray *existing,
    NSDictionary<NSString *, id> *entry,
    NSUInteger limit
) {
    NSMutableArray<NSDictionary<NSString *, id> *> *entries = [NSMutableArray array];
    if ([existing isKindOfClass:NSArray.class]) {
        for (id item in existing) {
            if ([item isKindOfClass:NSDictionary.class]) [entries addObject:item];
        }
    }
    if ([entry isKindOfClass:NSDictionary.class]) [entries addObject:entry];
    if (limit == 0) return @[];
    while (entries.count > limit) [entries removeObjectAtIndex:0];
    return [entries copy];
}

BOOL MFLauncherVisibilityLogAppendToPath(NSString *path, NSDictionary<NSString *, id> *entry) {
    if (![path isKindOfClass:NSString.class] || path.length == 0 ||
        ![entry isKindOfClass:NSDictionary.class]) {
        return NO;
    }
    NSMutableDictionary<NSString *, id> *stamped = [entry mutableCopy];
    if (stamped[@"at"] == nil) stamped[@"at"] = NSDate.date;
    NSArray *existing = [NSArray arrayWithContentsOfFile:path];
    NSArray *trimmed = MFLauncherVisibilityLogTrimmed(existing, stamped, MFLauncherVisibilityLogLimit);
    return [trimmed writeToFile:path atomically:YES];
}

BOOL MFLauncherVisibilityLogAppend(NSDictionary<NSString *, id> *entry) {
    return MFLauncherVisibilityLogAppendToPath(MFLauncherVisibilityLogPath, entry);
}
