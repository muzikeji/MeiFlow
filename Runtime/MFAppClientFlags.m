#import "MFAppClientFlags.h"
#import "MFPreferences.h"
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
    MFPreferencesSynchronize();
    id verbose = MFPreferencesCopyValue(@"DiagnosticsVerboseLogging");
    id keyboard = MFPreferencesCopyValue(@"KeyboardExternalizationEnabled");
    id barrage = MFPreferencesCopyValue(@"BarrageEnabled");
    MFAppClientFlagsPublish(MFAppClientFlagsFromPreferenceValues(verbose, keyboard, barrage));
}

void MFAppClientFlagsStartPublishing(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        MFAppClientFlagsPublishFromPreferences();
        // The dylib's one preferences.changed observer (audit D18); republish on
        // the main thread as before.
        MFPreferencesStartObservingChanges();
        [NSNotificationCenter.defaultCenter addObserverForName:MFPreferencesDidChangeNotification object:nil
                                                         queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *notification) {
            MFAppClientFlagsPublishFromPreferences();
        }];
    });
}
