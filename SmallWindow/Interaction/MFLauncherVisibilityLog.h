#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Durable record of the panda orb's visibility decisions (454). Launcher
// interaction events reach the session history only when a later window
// session flushes them, and that buffer is bounded, so an orb that vanishes
// without a window being opened afterwards left no trace. This file keeps the
// last entries on disk, written on change only, and is removed by "reset all
// settings" like every other com.xcode.meiflow.*.plist.
FOUNDATION_EXPORT NSString * const MFLauncherVisibilityLogPath;
FOUNDATION_EXPORT NSUInteger const MFLauncherVisibilityLogLimit;

// Pure: the existing entries plus the new one, oldest dropped past the limit.
FOUNDATION_EXPORT NSArray<NSDictionary<NSString *, id> *> *MFLauncherVisibilityLogTrimmed(
    NSArray *_Nullable existing,
    NSDictionary<NSString *, id> *entry,
    NSUInteger limit);

// Reads the file at path, appends the entry (stamped with "at" when missing)
// and writes it back atomically. Returns NO when the write failed.
FOUNDATION_EXPORT BOOL MFLauncherVisibilityLogAppendToPath(
    NSString *path, NSDictionary<NSString *, id> *entry);
FOUNDATION_EXPORT BOOL MFLauncherVisibilityLogAppend(NSDictionary<NSString *, id> *entry);

NS_ASSUME_NONNULL_END
