#pragma once
#import <Foundation/Foundation.h>
#include <notify.h>

// Sandboxed Apps cannot read the com.xcode.meiflow preference domain, so
// SpringBoard publishes the few settings an App needs as notify(3) state (431),
// the same channel the camera scope hint (407) and function shortcuts (421)
// already read from Apps. The upper 32 bits carry a signature: an unset name
// (state 0) is "not published yet", never "everything off", and the App keeps
// its pre-431 behavior. SpringBoard posts the name after every change.
// Codec and reader are header-only so MFVerboseLogging.h stays header-only.
NS_ASSUME_NONNULL_BEGIN

#define MF_NOTIFY_APP_CLIENT_FLAGS "com.xcode.meiflow.app-client-flags"
#define MF_APP_CLIENT_FLAGS_SIGNATURE (0x4D464346ull << 32)

typedef NS_OPTIONS(uint32_t, MFAppClientFlags) {
    MFAppClientFlagVerboseLogging = 1u << 0,          // DiagnosticsVerboseLogging, default NO
    MFAppClientFlagKeyboardExternalization = 1u << 1, // KeyboardExternalizationEnabled, default NO
    MFAppClientFlagBarrage = 1u << 2,                 // BarrageEnabled, default YES
};

static inline uint64_t MFAppClientFlagsEncode(MFAppClientFlags flags) {
    return MF_APP_CLIENT_FLAGS_SIGNATURE | (uint64_t)flags;
}

static inline BOOL MFAppClientFlagsDecode(uint64_t state, MFAppClientFlags * _Nullable flags) {
    if ((state & 0xFFFFFFFF00000000ull) != MF_APP_CLIENT_FLAGS_SIGNATURE) return NO;
    if (flags != NULL) *flags = (MFAppClientFlags)(state & 0xFFFFFFFFull);
    return YES;
}

// NO while SpringBoard has not published (or notify is unavailable).
static inline BOOL MFAppClientFlagsRead(MFAppClientFlags * _Nullable flags) {
    int token = NOTIFY_TOKEN_INVALID;
    if (notify_register_check(MF_NOTIFY_APP_CLIENT_FLAGS, &token) != NOTIFY_STATUS_OK) return NO;
    uint64_t state = 0;
    uint32_t status = notify_get_state(token, &state);
    notify_cancel(token);
    return status == NOTIFY_STATUS_OK && MFAppClientFlagsDecode(state, flags);
}

// App launch decisions: a switch counts as on until SpringBoard has
// published, so an App started before it keeps the pre-431 behavior.
static inline BOOL MFAppClientFlagsPermit(BOOL published, MFAppClientFlags flags, MFAppClientFlags flag) {
    return !published || (flags & flag) != 0;
}

// SpringBoard and Settings read the domain itself, as do daemons and test
// hosts without a bundle; every other bundle reads the published flags.
static inline BOOL MFAppClientFlagsGovernBundle(NSString * _Nullable bundleIdentifier) {
    return bundleIdentifier.length > 0 &&
        ![bundleIdentifier isEqualToString:@"com.apple.springboard"] &&
        ![bundleIdentifier isEqualToString:@"com.apple.Preferences"];
}

// SpringBoard side (MFAppClientFlags.m).
FOUNDATION_EXPORT MFAppClientFlags MFAppClientFlagsFromPreferenceValues(
    id _Nullable verboseLogging, id _Nullable keyboardExternalization, id _Nullable barrage);
// Publishes now and after every com.xcode.meiflow/preferences.changed; holds
// the name for the process lifetime so the state outlives each App reader.
FOUNDATION_EXPORT void MFAppClientFlagsStartPublishing(void);
FOUNDATION_EXPORT uint32_t MFAppClientFlagsPublish(MFAppClientFlags flags);

NS_ASSUME_NONNULL_END
