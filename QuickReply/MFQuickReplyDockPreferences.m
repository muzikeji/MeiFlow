#import "MFQuickReplyDockPreferences.h"
#import "../Runtime/MFConstants.h"

#import "MFQuickReplyLimits.h"

NSString * const MFQuickReplyDockPreferenceDomain = MF_NS(MF_PREFERENCES_DOMAIN);
NSString * const MFQuickReplyDockPreferencesChangedNotification =
    MF_NS(MF_PREFERENCES_CHANGED_NOTIFICATION);
NSString * const MFQuickReplyDockPinnedHandlePreferenceKey =
    @"QuickReplyPinnedOpaqueHandle";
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

BOOL MFQuickReplyDockSavePinnedHandleForBundleIdentifier(
        NSString *handle,
        NSString *bundleIdentifier) {
    NSString *key = MFQuickReplyDockPlatformPreferenceKey(
        MFQuickReplyDockPinnedHandlePreferenceKey, bundleIdentifier);
    if (key.length == 0 || (handle != nil && !MFQuickReplyDockPersistentHandleIsValid(handle))) {
        return NO;
    }
    CFPreferencesSetAppValue(
        (__bridge CFStringRef)key,
        MFQuickReplyDockPersistentHandleIsValid(handle) ?
            (__bridge CFPropertyListRef)handle : NULL,
        (__bridge CFStringRef)MFQuickReplyDockPreferenceDomain
    );
    return MFQuickReplyDockSynchronizePreferences();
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

BOOL MFQuickReplyDockClearBlacklistedHandlesForBundleIdentifier(
        NSString *bundleIdentifier) {
    return MFQuickReplyDockSaveBlacklistedHandles(
        [NSSet set], bundleIdentifier);
}
