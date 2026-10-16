#import "MFAppClientFlags.h"
#import "MFConstants.h"

static BOOL MFAppClientFlagsBool(id value, BOOL defaultValue) {
    return [value respondsToSelector:@selector(boolValue)] ? [value boolValue] : defaultValue;
}

MFAppClientFlags MFAppClientFlagsFromPreferenceValues(id verboseLogging, id keyboardExternalization, id barrage) {
    MFAppClientFlags flags = 0;
    if (MFAppClientFlagsBool(verboseLogging, NO)) flags |= MFAppClientFlagVerboseLogging;
    if (MFAppClientFlagsBool(keyboardExternalization, NO)) flags |= MFAppClientFlagKeyboardExternalization;
    if (MFAppClientFlagsBool(barrage, YES)) flags |= MFAppClientFlagBarrage;
    return flags;
}

// notify keeps a name's state only while someone holds it: the token stays
// registered for the process lifetime. Main thread only.
uint32_t MFAppClientFlagsPublish(MFAppClientFlags flags) {
    static int token = NOTIFY_TOKEN_INVALID;
    static uint64_t lastState;
    if (token == NOTIFY_TOKEN_INVALID) {
        uint32_t registration = notify_register_check(MF_NOTIFY_APP_CLIENT_FLAGS, &token);
        if (registration != NOTIFY_STATUS_OK) {
            token = NOTIFY_TOKEN_INVALID;
            NSLog(@"[MeiFlow] app-client-flags event=publish-failed registration=%u", registration);
            return registration;
        }
    }
    uint64_t state = MFAppClientFlagsEncode(flags);
    if (state == lastState) return NOTIFY_STATUS_OK;
    uint32_t status = notify_set_state(token, state);
    if (status == NOTIFY_STATUS_OK) {
        lastState = state;
        notify_post(MF_NOTIFY_APP_CLIENT_FLAGS);
    }
    NSLog(@"[MeiFlow] app-client-flags event=published verbose=%d keyboardExternalization=%d barrage=%d status=%u",
          (flags & MFAppClientFlagVerboseLogging) != 0,
          (flags & MFAppClientFlagKeyboardExternalization) != 0,
          (flags & MFAppClientFlagBarrage) != 0, status);
    return status;
}

static void MFAppClientFlagsPublishFromPreferences(void) {
    CFStringRef domain = CFSTR(MF_PREFERENCES_DOMAIN);
    CFPreferencesAppSynchronize(domain);
    id verbose = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("DiagnosticsVerboseLogging"), domain));
    id keyboard = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("KeyboardExternalizationEnabled"), domain));
    id barrage = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("BarrageEnabled"), domain));
    MFAppClientFlagsPublish(MFAppClientFlagsFromPreferenceValues(verbose, keyboard, barrage));
}

static void MFAppClientFlagsPreferencesChanged(__unused CFNotificationCenterRef center, __unused void *observer,
                                               __unused CFNotificationName name, __unused const void *object,
                                               __unused CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{ MFAppClientFlagsPublishFromPreferences(); });
}

void MFAppClientFlagsStartPublishing(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        MFAppClientFlagsPublishFromPreferences();
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                        MFAppClientFlagsPreferencesChanged,
                                        CFSTR("com.xcode.meiflow/preferences.changed"), NULL,
                                        CFNotificationSuspensionBehaviorCoalesce);
    });
}
