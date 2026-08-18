#import "MFQuickReplyDockPreferences.h"

#import "MFQuickReplyLimits.h"

NSString * const MFQuickReplyDockPreferenceDomain = @"com.xcode.meiflow";
NSString * const MFQuickReplyDockPreferencesChangedNotification =
    @"com.xcode.meiflow/preferences.changed";
NSString * const MFQuickReplyDockPinnedHandlePreferenceKey =
    @"QuickReplyPinnedOpaqueHandle";
NSString * const MFQuickReplyDockFrequentEnabledPreferenceKey =
    @"QuickReplyFrequentSessionsEnabled";
NSString * const MFQuickReplyDockBlacklistPreferenceKey =
    @"QuickReplyDockBlacklistedOpaqueHandles";

BOOL MFQuickReplyDockPersistentHandleIsValid(id value) {
    return [value isKindOfClass:NSString.class] &&
        [(NSString *)value length] == 36 &&
        [[NSUUID alloc] initWithUUIDString:value] != nil;
}

static id MFQuickReplyDockCopyPreference(NSString *key) {
    CFPropertyListRef value = CFPreferencesCopyAppValue(
        (__bridge CFStringRef)key,
        (__bridge CFStringRef)MFQuickReplyDockPreferenceDomain
    );
    return CFBridgingRelease(value);
}

static NSString *MFQuickReplyDockPlatformPreferenceKey(
    NSString *baseKey,
    NSString *bundleIdentifier
) {
    if ([baseKey isEqualToString:
            MFQuickReplyDockFrequentEnabledPreferenceKey] &&
        ([bundleIdentifier isEqualToString:@"com.tencent.xin"] ||
         [bundleIdentifier isEqualToString:@"com.tencent.mqq"] ||
         [bundleIdentifier isEqualToString:
            @"com.ss.iphone.ugc.Aweme"])) {
        return baseKey;
    }
    if ([bundleIdentifier isEqualToString:@"com.tencent.xin"]) {
        return baseKey;
    }
    if ([bundleIdentifier isEqualToString:@"com.tencent.mqq"]) {
        return [baseKey stringByAppendingString:@".QQ"];
    }
    if ([bundleIdentifier isEqualToString:
            @"com.ss.iphone.ugc.Aweme"]) {
        return [baseKey stringByAppendingString:@".Douyin"];
    }
    return nil;
}

static BOOL MFQuickReplyDockSynchronizePreferences(void) {
    return CFPreferencesAppSynchronize(
        (__bridge CFStringRef)MFQuickReplyDockPreferenceDomain
    );
}

static void MFQuickReplyDockPostPreferencesChanged(void) {
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge CFStringRef)MFQuickReplyDockPreferencesChangedNotification,
        NULL,
        NULL,
        true
    );
}

NSString *MFQuickReplyDockLoadPinnedHandle(void) {
    return MFQuickReplyDockLoadPinnedHandleForBundleIdentifier(
        @"com.tencent.xin");
}

NSString *MFQuickReplyDockLoadPinnedHandleForBundleIdentifier(
        NSString *bundleIdentifier) {
    NSString *key = MFQuickReplyDockPlatformPreferenceKey(
        MFQuickReplyDockPinnedHandlePreferenceKey, bundleIdentifier);
    if (key.length == 0) {
        return nil;
    }
    id object = MFQuickReplyDockCopyPreference(
        key
    );
    return MFQuickReplyDockPersistentHandleIsValid(object) ?
        [object copy] : nil;
}

void MFQuickReplyDockSavePinnedHandle(NSString *handle) {
    MFQuickReplyDockSavePinnedHandleForBundleIdentifier(
        handle, @"com.tencent.xin");
}

void MFQuickReplyDockSavePinnedHandleForBundleIdentifier(
        NSString *handle,
        NSString *bundleIdentifier) {
    NSString *key = MFQuickReplyDockPlatformPreferenceKey(
        MFQuickReplyDockPinnedHandlePreferenceKey, bundleIdentifier);
    if (key.length == 0) {
        return;
    }
    CFPreferencesSetAppValue(
        (__bridge CFStringRef)key,
        MFQuickReplyDockPersistentHandleIsValid(handle) ?
            (__bridge CFPropertyListRef)handle : NULL,
        (__bridge CFStringRef)MFQuickReplyDockPreferenceDomain
    );
    MFQuickReplyDockSynchronizePreferences();
}

BOOL MFQuickReplyDockLoadFrequentEnabled(void) {
    return MFQuickReplyDockLoadFrequentEnabledForBundleIdentifier(
        @"com.tencent.xin");
}

BOOL MFQuickReplyDockLoadFrequentEnabledForBundleIdentifier(
        NSString *bundleIdentifier) {
    NSString *key = MFQuickReplyDockPlatformPreferenceKey(
        MFQuickReplyDockFrequentEnabledPreferenceKey, bundleIdentifier);
    if (key.length == 0) {
        return YES;
    }
    id object = MFQuickReplyDockCopyPreference(
        key
    );
    if (object == nil) {
        return YES;
    }
    if (![object isKindOfClass:NSNumber.class] ||
        CFGetTypeID((__bridge CFTypeRef)object) != CFBooleanGetTypeID()) {
        return YES;
    }
    return [object boolValue];
}

NSSet<NSString *> *MFQuickReplyDockLoadBlacklistedHandles(void) {
    return MFQuickReplyDockLoadBlacklistedHandlesForBundleIdentifier(
        @"com.tencent.xin");
}

NSSet<NSString *> *
MFQuickReplyDockLoadBlacklistedHandlesForBundleIdentifier(
        NSString *bundleIdentifier) {
    NSString *key = MFQuickReplyDockPlatformPreferenceKey(
        MFQuickReplyDockBlacklistPreferenceKey, bundleIdentifier);
    if (key.length == 0) {
        return [NSSet set];
    }
    id object = MFQuickReplyDockCopyPreference(
        key
    );
    if (![object isKindOfClass:NSArray.class]) {
        return [NSSet set];
    }
    NSMutableSet<NSString *> *handles = [NSMutableSet set];
    for (id candidate in (NSArray *)object) {
        if (handles.count >= MFQuickReplySessionCountSafetyLimit) {
            break;
        }
        if (MFQuickReplyDockPersistentHandleIsValid(candidate)) {
            [handles addObject:[candidate copy]];
        }
    }
    return [handles copy];
}

static BOOL MFQuickReplyDockSaveBlacklistedHandles(
    NSSet<NSString *> *handles,
    NSString *bundleIdentifier
) {
    if (handles.count > MFQuickReplySessionCountSafetyLimit) {
        return NO;
    }
    for (id handle in handles) {
        if (!MFQuickReplyDockPersistentHandleIsValid(handle)) {
            return NO;
        }
    }
    NSArray<NSString *> *ordered = [handles.allObjects
        sortedArrayUsingSelector:@selector(compare:)];
    NSString *key = MFQuickReplyDockPlatformPreferenceKey(
        MFQuickReplyDockBlacklistPreferenceKey, bundleIdentifier);
    if (key.length == 0) {
        return NO;
    }
    CFPreferencesSetAppValue(
        (__bridge CFStringRef)key,
        (__bridge CFPropertyListRef)ordered,
        (__bridge CFStringRef)MFQuickReplyDockPreferenceDomain
    );
    if (!MFQuickReplyDockSynchronizePreferences()) {
        return NO;
    }
    MFQuickReplyDockPostPreferencesChanged();
    return YES;
}

BOOL MFQuickReplyDockAddBlacklistedHandle(NSString *handle) {
    return MFQuickReplyDockAddBlacklistedHandleForBundleIdentifier(
        handle, @"com.tencent.xin");
}

BOOL MFQuickReplyDockAddBlacklistedHandleForBundleIdentifier(
        NSString *handle,
        NSString *bundleIdentifier) {
    if (!MFQuickReplyDockPersistentHandleIsValid(handle)) {
        return NO;
    }
    NSMutableSet<NSString *> *handles =
        [MFQuickReplyDockLoadBlacklistedHandlesForBundleIdentifier(
            bundleIdentifier) mutableCopy];
    if ([handles containsObject:handle]) {
        return YES;
    }
    if (handles.count >= MFQuickReplySessionCountSafetyLimit) {
        return NO;
    }
    [handles addObject:handle];
    return MFQuickReplyDockSaveBlacklistedHandles(handles,
                                                   bundleIdentifier);
}

BOOL MFQuickReplyDockRemoveBlacklistedHandle(NSString *handle) {
    return MFQuickReplyDockRemoveBlacklistedHandleForBundleIdentifier(
        handle, @"com.tencent.xin");
}

BOOL MFQuickReplyDockRemoveBlacklistedHandleForBundleIdentifier(
        NSString *handle,
        NSString *bundleIdentifier) {
    if (!MFQuickReplyDockPersistentHandleIsValid(handle)) {
        return NO;
    }
    NSMutableSet<NSString *> *handles =
        [MFQuickReplyDockLoadBlacklistedHandlesForBundleIdentifier(
            bundleIdentifier) mutableCopy];
    if (![handles containsObject:handle]) {
        return YES;
    }
    [handles removeObject:handle];
    return MFQuickReplyDockSaveBlacklistedHandles(handles,
                                                   bundleIdentifier);
}
