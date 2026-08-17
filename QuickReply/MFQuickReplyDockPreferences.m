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
    id object = MFQuickReplyDockCopyPreference(
        MFQuickReplyDockPinnedHandlePreferenceKey
    );
    return MFQuickReplyDockPersistentHandleIsValid(object) ?
        [object copy] : nil;
}

void MFQuickReplyDockSavePinnedHandle(NSString *handle) {
    CFPreferencesSetAppValue(
        (__bridge CFStringRef)MFQuickReplyDockPinnedHandlePreferenceKey,
        MFQuickReplyDockPersistentHandleIsValid(handle) ?
            (__bridge CFPropertyListRef)handle : NULL,
        (__bridge CFStringRef)MFQuickReplyDockPreferenceDomain
    );
    MFQuickReplyDockSynchronizePreferences();
}

BOOL MFQuickReplyDockLoadFrequentEnabled(void) {
    id object = MFQuickReplyDockCopyPreference(
        MFQuickReplyDockFrequentEnabledPreferenceKey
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
    id object = MFQuickReplyDockCopyPreference(
        MFQuickReplyDockBlacklistPreferenceKey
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
    NSSet<NSString *> *handles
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
    CFPreferencesSetAppValue(
        (__bridge CFStringRef)MFQuickReplyDockBlacklistPreferenceKey,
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
    if (!MFQuickReplyDockPersistentHandleIsValid(handle)) {
        return NO;
    }
    NSMutableSet<NSString *> *handles =
        [MFQuickReplyDockLoadBlacklistedHandles() mutableCopy];
    if ([handles containsObject:handle]) {
        return YES;
    }
    if (handles.count >= MFQuickReplySessionCountSafetyLimit) {
        return NO;
    }
    [handles addObject:handle];
    return MFQuickReplyDockSaveBlacklistedHandles(handles);
}

BOOL MFQuickReplyDockRemoveBlacklistedHandle(NSString *handle) {
    if (!MFQuickReplyDockPersistentHandleIsValid(handle)) {
        return NO;
    }
    NSMutableSet<NSString *> *handles =
        [MFQuickReplyDockLoadBlacklistedHandles() mutableCopy];
    if (![handles containsObject:handle]) {
        return YES;
    }
    [handles removeObject:handle];
    return MFQuickReplyDockSaveBlacklistedHandles(handles);
}
