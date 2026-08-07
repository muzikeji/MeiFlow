#import "MFSmallWindowRuntimeProbe.h"

#import "MFSmallWindowRuntimeCapabilities.h"
#import "MFTrollOpenEntityInitializerObserver.h"
#import "MFSceneWorkspaceOwnershipProbe.h"
#import "MFSceneTransactionRuntimeProbe.h"
#import "MFSmallWindowFunctionalTestController.h"
#import "MFSmallWindowHostConstructionProbe.h"
#import "MFSmallWindowLifecycleProbe.h"
#import "MFSmallWindowSceneDiscovery.h"

static CFStringRef const MFSmallWindowPreferencesDomain =
    CFSTR("com.xcode.meiflow");
static CFStringRef const MFSmallWindowRuntimeReportKey =
    CFSTR("SmallWindowRuntimeReport");
static CFStringRef const MFRetiredSceneLifecycleTransactionReportKey =
    CFSTR("SmallWindowSceneLifecycleTransactionReport");
static CFStringRef const MFArchivedSceneLifecycleTransactionReportKey =
    CFSTR("SmallWindowLegacyTransactionReportArchived");
static CFStringRef const MFSmallWindowProbeRequestNotification =
    CFSTR("com.xcode.meiflow.small-window.probe-request");
static CFStringRef const MFSmallWindowHostConstructionRequestNotification =
    CFSTR("com.xcode.meiflow.small-window.host-construction-request");
static CFStringRef const MFSmallWindowLifecycleProbeRequestNotification =
    CFSTR("com.xcode.meiflow.small-window.lifecycle-probe-request");
static CFStringRef const MFSceneTransactionProbeRequestNotification =
    CFSTR("com.xcode.meiflow.small-window.transaction-probe-request");
static CFStringRef const MFSceneOwnershipProbeRequestNotification =
    CFSTR("com.xcode.meiflow.small-window.scene-ownership-probe-request");
static CFStringRef const MFFunctionalSceneSessionRequestNotification =
    CFSTR("com.xcode.meiflow.small-window.functional-session-request");

static void MFArchiveRetiredSceneLifecycleTransactionReportIfNeeded(void) {
    CFPropertyListRef retainedLegacyReport = CFPreferencesCopyAppValue(
        MFRetiredSceneLifecycleTransactionReportKey,
        MFSmallWindowPreferencesDomain
    );
    if (retainedLegacyReport == NULL) {
        return;
    }
    id legacyReport = CFBridgingRelease(retainedLegacyReport);
    NSDictionary<NSString *, id> *archive = @{
        @"archivedAt": [NSDate date],
        @"archivedByVersion": @"0.6.3",
        @"reason": @"legacy-only-scene-transaction-retired-after-0.5.9-crash",
        @"report": legacyReport
    };
    CFPreferencesSetAppValue(
        MFArchivedSceneLifecycleTransactionReportKey,
        (__bridge CFPropertyListRef)archive,
        MFSmallWindowPreferencesDomain
    );
    CFPreferencesSetAppValue(
        MFRetiredSceneLifecycleTransactionReportKey,
        NULL,
        MFSmallWindowPreferencesDomain
    );
    CFPreferencesAppSynchronize(MFSmallWindowPreferencesDomain);
}

static void MFCaptureAndPersistSmallWindowRuntimeReport(NSString *trigger) {
    MFSmallWindowRuntimeCapabilities *capabilities =
        [MFSmallWindowRuntimeCapabilities captureCurrentRuntime];
    NSDictionary<NSString *, id> *report =
        [capabilities propertyListRepresentation];
    NSMutableDictionary<NSString *, id> *persistedReport =
        [report mutableCopy];
    persistedReport[@"capturedAt"] = [NSDate date];
    persistedReport[@"processIdentifier"] =
        @(NSProcessInfo.processInfo.processIdentifier);
    persistedReport[@"generation"] = NSUUID.UUID.UUIDString;
    persistedReport[@"packageVersion"] = @"0.6.3";
    persistedReport[@"reportSchemaVersion"] = @2;
    persistedReport[@"trigger"] = trigger ?: @"unknown";
    persistedReport[@"sceneDiscovery"] =
        [MFSmallWindowSceneDiscovery captureForBundleIdentifiers:@[
            @"com.apple.Preferences",
            @"com.tencent.xin",
            @"com.ss.iphone.ugc.Aweme"
        ]];
    CFPreferencesSetAppValue(
        MFSmallWindowRuntimeReportKey,
        (__bridge CFPropertyListRef)[persistedReport copy],
        MFSmallWindowPreferencesDomain
    );
    Boolean synchronized =
        CFPreferencesAppSynchronize(MFSmallWindowPreferencesDomain);
    NSLog(@"[MeiFlow] small-window probe mode=read-only os=%@ strategy=%@ sceneManager=%@ appLookup=%@ hostLayer=%@ runningBoard=%@",
          NSProcessInfo.processInfo.operatingSystemVersionString,
          report[@"strategy"],
          report[@"hasSceneManagerPath"],
          report[@"hasApplicationLookupPath"],
          report[@"hasSceneLayerHostPath"],
          report[@"hasRunningBoardAssertionSymbols"]);

    NSDictionary<NSString *, NSDictionary<NSString *, id> *> *symbols =
        report[@"symbols"];
    for (NSString *className in [symbols.allKeys
        sortedArrayUsingSelector:@selector(compare:)]) {
        NSDictionary<NSString *, id> *classReport = symbols[className];
        NSDictionary<NSString *, NSDictionary<NSString *, id> *> *selectors =
            classReport[@"selectors"];
        NSMutableArray<NSString *> *availableSelectors = [NSMutableArray array];
        for (NSString *selectorName in [selectors.allKeys
            sortedArrayUsingSelector:@selector(compare:)]) {
            NSDictionary<NSString *, id> *selectorReport = selectors[selectorName];
            if ([selectorReport[@"available"] boolValue]) {
                NSString *types = selectorReport[@"types"];
                [availableSelectors addObject:[NSString stringWithFormat:@"%@[%@]",
                                                                         selectorName,
                                                                         types ?: @""]];
            }
        }
        NSLog(@"[MeiFlow] small-window probe class=%@ available=%@ selectors=%@",
              className,
              classReport[@"available"],
              [availableSelectors componentsJoinedByString:@","]);
    }
    NSUInteger matchCount =
        [persistedReport[@"sceneDiscovery"][@"sceneManager"][@"matches"] count];
    NSLog(@"[MeiFlow] small-window probe complete action=none persisted=%@ sceneMatches=%lu",
          synchronized ? @"yes" : @"no",
          (unsigned long)matchCount);
}

static void MFSmallWindowProbeRequestCallback(
    __unused CFNotificationCenterRef center,
    __unused void *observer,
    __unused CFStringRef name,
    __unused const void *object,
    __unused CFDictionaryRef userInfo
) {
    dispatch_async(dispatch_get_main_queue(), ^{
        MFCaptureAndPersistSmallWindowRuntimeReport(@"settings-button");
    });
}

static void MFSmallWindowHostConstructionRequestCallback(
    __unused CFNotificationCenterRef center,
    __unused void *observer,
    __unused CFStringRef name,
    __unused const void *object,
    __unused CFDictionaryRef userInfo
) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [MFSmallWindowHostConstructionProbe captureSettingsSceneConstructionResult];
    });
}

static void MFSceneTransactionProbeRequestCallback(
    __unused CFNotificationCenterRef center,
    __unused void *observer,
    __unused CFStringRef name,
    __unused const void *object,
    __unused CFDictionaryRef userInfo
) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [MFSceneTransactionRuntimeProbe captureSettingsSceneTransactionSurface];
    });
}

static void MFSceneOwnershipProbeRequestCallback(
    __unused CFNotificationCenterRef center,
    __unused void *observer,
    __unused CFStringRef name,
    __unused const void *object,
    __unused CFDictionaryRef userInfo
) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [MFSceneWorkspaceOwnershipProbe captureSettingsSceneOwnership];
    });
}

static void MFFunctionalSceneSessionRequestCallback(
    __unused CFNotificationCenterRef center,
    __unused void *observer,
    __unused CFStringRef name,
    __unused const void *object,
    __unused CFDictionaryRef userInfo
) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[MFSmallWindowFunctionalTestController sharedController]
            openManagedWeChatSession];
    });
}

static void MFSmallWindowLifecycleProbeRequestCallback(
    __unused CFNotificationCenterRef center,
    __unused void *observer,
    __unused CFStringRef name,
    __unused const void *object,
    __unused CFDictionaryRef userInfo
) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[MFSmallWindowLifecycleProbe sharedProbe]
            startSettingsSceneLifecycleCapture];
    });
}

@implementation MFSmallWindowRuntimeProbe

+ (void)runOnce {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        MFArchiveRetiredSceneLifecycleTransactionReportIfNeeded();
        [MFTrollOpenEntityInitializerObserver startListening];
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            NULL,
            MFSmallWindowProbeRequestCallback,
            MFSmallWindowProbeRequestNotification,
            NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately
        );
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            NULL,
            MFSceneTransactionProbeRequestCallback,
            MFSceneTransactionProbeRequestNotification,
            NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately
        );
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            NULL,
            MFSceneOwnershipProbeRequestCallback,
            MFSceneOwnershipProbeRequestNotification,
            NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately
        );
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            NULL,
            MFFunctionalSceneSessionRequestCallback,
            MFFunctionalSceneSessionRequestNotification,
            NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately
        );
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            NULL,
            MFSmallWindowLifecycleProbeRequestCallback,
            MFSmallWindowLifecycleProbeRequestNotification,
            NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately
        );
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            NULL,
            MFSmallWindowHostConstructionRequestCallback,
            MFSmallWindowHostConstructionRequestNotification,
            NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately
        );
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)(3.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            MFCaptureAndPersistSmallWindowRuntimeReport(@"automatic-post-injection");
        });
    });
}

@end
