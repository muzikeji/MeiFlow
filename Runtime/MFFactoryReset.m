#import "MFFactoryReset.h"
#import "MFConstants.h"
#include <spawn.h>
#include <unistd.h>
#include <sys/wait.h>
#include <errno.h>
#if __has_include(<roothide.h>)
#import <roothide.h>
#endif

CFStringRef const MFFactoryResetRequestNotification = CFSTR("com.xcode.meiflow.factory-reset.request");
static CFStringRef const MFResetClientNotification = CFSTR("com.xcode.meiflow.factory-reset.clients");
static CFStringRef const MFResetDomain = CFSTR(MF_PREFERENCES_DOMAIN);
static CFStringRef const MFResetPendingKey = CFSTR("FactoryResetPending");
static CFStringRef const MFResetIdentifierKey = CFSTR("FactoryResetIdentifier");
static CFStringRef const MFResetResultKey = CFSTR("FactoryResetResult");
static NSString * const MFResetReceipt = @"Library/Preferences/com.xcode.meiflow.reset-receipt.plist";

NSArray<NSString *> *MFFactoryResetOwnedContainerPaths(void) {
    return @[@"Library/Application Support/MeiFlowQuickReplyIdentity",
             @"Library/Application Support/MeiFlowQuickReplyDiagnostics",
             @"Library/Application Support/MeiFlowQuickReplySpringBoard",
             @"Library/Caches/com.xcode.meiflow"];
}
BOOL MFFactoryResetOwnsPreferenceName(NSString *name) {
    // The custom landscape orb image goes too: reset brings back the panda.
    return [name isEqualToString:@"com.xcode.meiflow.plist"] ||
        ([name hasPrefix:@"com.xcode.meiflow."] && [name hasSuffix:@".plist"]) ||
        [name isEqualToString:@"com.xcode.meiflow.launcher-orb.png"] ||
        [name isEqualToString:@"com.xcode.meiflow.launcher-orb.gif"];
}
static BOOL MFResetConversationClient(NSString *bundle) {
    return [bundle isEqualToString:MF_NS(MF_BUNDLE_ID_DOUYIN)] ||
        [bundle isEqualToString:MF_NS(MF_BUNDLE_ID_QQ)] || [bundle hasPrefix:MF_NS(MF_BUNDLE_ID_QQ ".")] ||
        [bundle isEqualToString:MF_NS(MF_BUNDLE_ID_WECHAT)] || [bundle hasPrefix:MF_NS(MF_BUNDLE_ID_WECHAT ".")];
}
static BOOL MFResetRemove(NSString *path, NSMutableArray *failures) {
    NSFileManager *fm=NSFileManager.defaultManager;
    if (![fm fileExistsAtPath:path]) return YES;
    NSError *error=nil;
    if ([fm removeItemAtPath:path error:&error]) return YES;
    [failures addObject:@{@"item":path.lastPathComponent,@"error":error.localizedDescription ?: @"remove-failed"}];
    return NO;
}
static NSArray *MFResetDirectoryContents(NSFileManager *fm, NSString *path, NSMutableArray *failures) {
    NSError *error=nil;
    NSArray *names=[fm contentsOfDirectoryAtPath:path error:&error];
    if(names==nil && [fm fileExistsAtPath:path])
        [failures addObject:@{@"item":path.lastPathComponent,@"error":error.localizedDescription ?: @"enumeration-failed"}];
    return names ?: @[];
}
static BOOL MFResetHostDefaults(void) {
    NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
    for (NSString *key in defaults.dictionaryRepresentation) {
        if ([key hasPrefix:@"com.xcode.meiflow."]) [defaults removeObjectForKey:key];
    }
    return [defaults synchronize];
}
static void MFResetClient(CFNotificationCenterRef center,void *observer,CFStringRef name,const void *object,CFDictionaryRef info) {
    (void)center;(void)observer;(void)name;(void)object;(void)info;
    dispatch_async(dispatch_get_main_queue(), ^{
        // No old in-memory pseudonym/avatar publisher survives the reset.
        MFResetHostDefaults();
        _exit(0);
    });
}
static void MFResetWriteReceipt(NSString *container, NSString *resetIdentifier, NSMutableArray *failures) {
    NSString *path=[container stringByAppendingPathComponent:MFResetReceipt];
    NSError *error=nil;
    [NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent
        withIntermediateDirectories:YES attributes:nil error:&error];
    if (![@{@"reset":@YES,@"resetIdentifier":resetIdentifier} writeToFile:path atomically:YES])
        [failures addObject:@{@"item":MFResetReceipt,@"error":error.localizedDescription ?: @"receipt-write-failed"}];
}
static NSDictionary *MFResetPersistentData(NSString *mobile, CFStringRef domain) {
    NSFileManager *fm=NSFileManager.defaultManager;
    NSMutableArray *failures=[NSMutableArray array];
    NSString *resetIdentifier = CFBridgingRelease(CFPreferencesCopyAppValue(MFResetIdentifierKey,domain));
    if (![resetIdentifier isKindOfClass:NSString.class] || resetIdentifier.length == 0) resetIdentifier = NSUUID.UUID.UUIDString;
    NSArray *keys=CFBridgingRelease(CFPreferencesCopyKeyList(domain,kCFPreferencesCurrentUser,kCFPreferencesAnyHost));
    CFPreferencesSetMultiple(NULL,(__bridge CFArrayRef)(keys ?: @[]),domain,kCFPreferencesCurrentUser,kCFPreferencesAnyHost);
    if (!CFPreferencesSynchronize(domain,kCFPreferencesCurrentUser,kCFPreferencesAnyHost))
        [failures addObject:@{@"item":@"settings",@"error":@"preferences-sync-failed"}];
    NSString *prefs=[mobile stringByAppendingPathComponent:@"Library/Preferences"];
    for (NSString *name in MFResetDirectoryContents(fm,prefs,failures)) {
        if (MFFactoryResetOwnsPreferenceName(name)) MFResetRemove([prefs stringByAppendingPathComponent:name],failures);
    }
    for (NSString *relative in MFFactoryResetOwnedContainerPaths())
        MFResetRemove([mobile stringByAppendingPathComponent:relative],failures);
    for (NSString *name in MFResetDirectoryContents(fm,mobile,failures)) {
        if ([name hasPrefix:@"MeiFlow-"] && [name hasSuffix:@"-launch-contrast-report.plist"])
            MFResetRemove([mobile stringByAppendingPathComponent:name],failures);
    }
    NSUInteger clients=0;
    for (NSString *base in @[[mobile stringByAppendingPathComponent:@"Containers/Data/Application"],[mobile stringByAppendingPathComponent:@"Containers/Data/PluginKitPlugin"]]) {
        NSError *enumerationError=nil;
        NSArray *names=[fm contentsOfDirectoryAtPath:base error:&enumerationError];
        if (names == nil && [fm fileExistsAtPath:base]) {
            [failures addObject:@{@"item":base.lastPathComponent,@"error":enumerationError.localizedDescription ?: @"enumeration-failed"}];
        }
        for (NSString *name in names) {
            NSString *container=[base stringByAppendingPathComponent:name];
            NSDictionary *metadata=[NSDictionary dictionaryWithContentsOfFile:
                [container stringByAppendingPathComponent:@".com.apple.mobile_container_manager.metadata.plist"]];
            BOOL affected=MFResetConversationClient(metadata[@"MCMMetadataIdentifier"] ?: @"");
            for (NSString *relative in MFFactoryResetOwnedContainerPaths()) {
                NSString *path=[container stringByAppendingPathComponent:relative];
                affected=affected || [fm fileExistsAtPath:path];
                MFResetRemove(path,failures);
            }
            if (affected) {MFResetWriteReceipt(container,resetIdentifier,failures);clients++;}
        }
    }
    NSString *groups=[mobile stringByAppendingPathComponent:@"Containers/Shared/AppGroup"];
    NSError *groupError=nil;
    NSArray *groupNames=[fm contentsOfDirectoryAtPath:groups error:&groupError];
    if (groupNames == nil && [fm fileExistsAtPath:groups])
        [failures addObject:@{@"item":@"AppGroup",@"error":groupError.localizedDescription ?: @"enumeration-failed"}];
    for (NSString *name in groupNames) {
        NSString *container=[groups stringByAppendingPathComponent:name];
        for (NSString *file in @[@"meiflow-qq-notification-identity-v1.bin",@"meiflow-wechat-notification-identity-v1.bin"])
            MFResetRemove([container stringByAppendingPathComponent:file],failures);
    }
    // Retain a visible retryable result, but do not repeat successful deletions
    // automatically: new user settings may have been written after this attempt.
    CFPreferencesSetAppValue(MFResetIdentifierKey,(__bridge CFStringRef)resetIdentifier,domain);
    CFPreferencesSetAppValue(MFResetPendingKey,failures.count == 0 ? NULL : kCFBooleanTrue,domain);
    if (!CFPreferencesAppSynchronize(domain))
        [failures addObject:@{@"item":@"reset-status",@"error":@"preferences-sync-failed"}];
    NSDictionary *result = @{@"resetIdentifier":resetIdentifier,@"status":failures.count==0 ? @"completed" : @"partial",
        @"completed":@(failures.count==0),@"failures":failures,@"clientReceipts":@(clients),@"time":NSDate.date};
    if (failures.count > 0) CFPreferencesSetAppValue(MFResetPendingKey,kCFBooleanTrue,domain);
    CFPreferencesSetAppValue(MFResetResultKey,(__bridge CFDictionaryRef)result,domain);
    CFPreferencesAppSynchronize(domain);
    return result;
}
static NSString *MFResetReloadExecutablePath(void) {
#if __has_include(<roothide.h>)
    NSString *path = jbroot(@"/usr/bin/sbreload");
#else
    NSString *path = @"/usr/bin/sbreload";
#endif
    return path.length > 0 && access(path.fileSystemRepresentation, X_OK) == 0 ? path : nil;
}
static void MFResetPublishStatus(NSDictionary *result) {
    CFPreferencesSetAppValue(MFResetResultKey,(__bridge CFDictionaryRef)result,MFResetDomain);
    CFPreferencesAppSynchronize(MFResetDomain);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        MFFactoryResetStatusChangedNotification,NULL,NULL,true);
}
static BOOL MFResetReloadChildSucceeded(pid_t waitedPID, pid_t expectedPID, int status) {
    return waitedPID == expectedPID && WIFEXITED(status) && WEXITSTATUS(status) == 0;
}
static void MFResetRequest(CFNotificationCenterRef center,void *observer,CFStringRef name,const void *object,CFDictionaryRef info) {
    (void)center;(void)observer;(void)name;(void)object;(void)info;
    dispatch_async(dispatch_get_main_queue(), ^{
        static BOOL requested=NO;if(requested)return;requested=YES;
        NSString *identifier = NSUUID.UUID.UUIDString;
        CFPreferencesSetAppValue(MFResetIdentifierKey,(__bridge CFStringRef)identifier,MFResetDomain);
        CFPreferencesSetAppValue(MFResetResultKey,(__bridge CFDictionaryRef)@{@"resetIdentifier":identifier,@"status":@"requested",@"completed":@NO},MFResetDomain);
        CFPreferencesSetAppValue(MFResetPendingKey,kCFBooleanTrue,MFResetDomain);
        if (!CFPreferencesAppSynchronize(MFResetDomain)) {
            requested=NO;NSLog(@"[MeiFlow] factory-reset stage=request-failed reason=preferences-sync");return;
        }
        NSString *reloadPath = MFResetReloadExecutablePath();
        if (reloadPath == nil) {
            requested=NO;
            MFResetPublishStatus(@{@"resetIdentifier":identifier,@"status":@"reload-failed",@"completed":@NO,
                @"failures":@[@{@"item":@"sbreload",@"error":@"mapped-executable-unavailable"}]});
            return;
        }
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),MFResetClientNotification,NULL,NULL,true);
        // The new SpringBoard removes stores before starting writers. The old
        // server cannot republish its current inventory after the deletion.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(0.3*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
            pid_t pid=0;char *args[]={(char *)reloadPath.fileSystemRepresentation,NULL};
            int result=posix_spawn(&pid,args[0],NULL,NULL,args,NULL);
            NSLog(@"[MeiFlow] factory-reset stage=reload-request result=%d",result);
            void (^finishReloadRequest)(BOOL, NSString *) = ^(BOOL success, NSString *failure) {
                NSString *current = CFBridgingRelease(CFPreferencesCopyAppValue(MFResetIdentifierKey,MFResetDomain));
                if (![current isEqualToString:identifier]) return;
                requested=NO;
                if (!success) {
                    MFResetPublishStatus(@{
                        @"resetIdentifier":identifier,@"status":@"reload-failed",@"completed":@NO,
                        @"failures":@[@{@"item":@"sbreload",@"error":failure ?: @"reload-failed"}]});
                }
            };
            if(result!=0) {
                finishReloadRequest(NO,[NSString stringWithFormat:@"spawn-%d",result]);
                return;
            }
            // Spawn success only proves the process started. A rejected reload
            // must release the request latch and remain visible/retryable.
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
                int status=0;pid_t waited;
                do { waited=waitpid(pid,&status,0); } while(waited<0 && errno==EINTR);
                BOOL succeeded=MFResetReloadChildSucceeded(waited,pid,status);
                NSString *failure=[NSString stringWithFormat:@"wait-%d-status-%d",(int)waited,status];
                dispatch_async(dispatch_get_main_queue(), ^{finishReloadRequest(succeeded,failure);});
            });
        });
    });
}
static BOOL MFResetShouldCleanAtStartup(BOOL pending, NSDictionary *result) {
    if (!pending) return NO;
    NSString *status = [result isKindOfClass:NSDictionary.class] ? result[@"status"] : nil;
    // A fresh confirmed request (or the previous version's unclassified pending
    // flag) runs once. Partial/reload failures need a fresh explicit request.
    return status == nil || [status isEqualToString:@"requested"];
}
void MFPrepareFactoryResetForProcess(NSString *bundleIdentifier) {
    if (![bundleIdentifier isEqualToString:@"com.apple.springboard"]) {
        NSString *receipt=[NSHomeDirectory() stringByAppendingPathComponent:MFResetReceipt];
        if ([NSFileManager.defaultManager fileExistsAtPath:receipt]) {
            if (MFResetHostDefaults())
                [NSFileManager.defaultManager removeItemAtPath:receipt error:nil];
        }
        if (MFResetConversationClient(bundleIdentifier))
            CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),NULL,MFResetClient,
                MFResetClientNotification,NULL,CFNotificationSuspensionBehaviorDeliverImmediately);
        return;
    }
    CFPreferencesAppSynchronize(MFResetDomain);
    BOOL pending=CFPreferencesGetAppBooleanValue(MFResetPendingKey,MFResetDomain,NULL);
    NSDictionary *previousResult = CFBridgingRelease(CFPreferencesCopyAppValue(MFResetResultKey,MFResetDomain));
    if (MFResetShouldCleanAtStartup(pending,previousResult)) {
        NSDictionary *result=MFResetPersistentData(@"/var/mobile",MFResetDomain);
        NSLog(@"[MeiFlow] factory-reset stage=storage-reset completed=%d clientReceipts=%@ failures=%@",
            [result[@"completed"] boolValue],result[@"clientReceipts"],result[@"failures"]);
        // Result describes this reset only. It is not a restored setting/cache.
        [result writeToFile:@"/var/mobile/Library/Preferences/com.xcode.meiflow.reset-result.plist" atomically:YES];
        MFResetPublishStatus(result);
    }
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),NULL,MFResetRequest,
        MFFactoryResetRequestNotification,NULL,CFNotificationSuspensionBehaviorDeliverImmediately);
}
