#pragma once
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>

// Per-frame traces and evidence dumps cost SpringBoard's main thread (device:
// about 300 lines a second during a shrink, 890 KB in five minutes) and, with a
// USB log relay attached, the whole device. They stay off unless the preference
// DiagnosticsVerboseLogging is YES; the cached value reloads when the settings
// page posts com.xcode.meiflow/preferences.changed. Decision-level lines (one
// per stage) are not gated. Header-only so test fixtures compile unchanged.
static BOOL MFVerboseLoggingCachedValue __attribute__((unused));

static void MFVerboseLoggingReload(void) __attribute__((unused));
static void MFVerboseLoggingReload(void) {
    CFStringRef domain = CFSTR("com.xcode.meiflow");
    CFPreferencesAppSynchronize(domain);
    CFPropertyListRef value = CFPreferencesCopyAppValue(CFSTR("DiagnosticsVerboseLogging"), domain);
    BOOL enabled = NO;
    if (value != NULL) {
        if (CFGetTypeID(value) == CFBooleanGetTypeID()) {
            enabled = CFBooleanGetValue((CFBooleanRef)value);
        } else if (CFGetTypeID(value) == CFNumberGetTypeID()) {
            int number = 0;
            CFNumberGetValue((CFNumberRef)value, kCFNumberIntType, &number);
            enabled = number != 0;
        }
        CFRelease(value);
    }
    MFVerboseLoggingCachedValue = enabled;
}

static void MFVerboseLoggingChanged(CFNotificationCenterRef center, void *observer, CFStringRef name,
                                    const void *object, CFDictionaryRef userInfo) __attribute__((unused));
static void MFVerboseLoggingChanged(CFNotificationCenterRef center, void *observer, CFStringRef name,
                                    const void *object, CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    MFVerboseLoggingReload();
}

static inline BOOL MFVerboseLoggingEnabled(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        MFVerboseLoggingReload();
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                        MFVerboseLoggingChanged,
                                        CFSTR("com.xcode.meiflow/preferences.changed"), NULL,
                                        CFNotificationSuspensionBehaviorCoalesce);
    });
    return MFVerboseLoggingCachedValue;
}

#ifndef MFVerboseLog
#define MFVerboseLog(...) do { if (MFVerboseLoggingEnabled()) NSLog(__VA_ARGS__); } while (0)
#endif
