#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
#define MFFactoryResetStatusChangedNotification CFSTR("com.xcode.meiflow.factory-reset.status-changed")
FOUNDATION_EXPORT CFStringRef const MFFactoryResetRequestNotification;
// Runs before any MeiFlow settings/cache consumer or writer is started.
FOUNDATION_EXPORT void MFPrepareFactoryResetForProcess(NSString *bundleIdentifier);
FOUNDATION_EXPORT NSArray<NSString *> *MFFactoryResetOwnedContainerPaths(void);
FOUNDATION_EXPORT BOOL MFFactoryResetOwnsPreferenceName(NSString *name);
NS_ASSUME_NONNULL_END
