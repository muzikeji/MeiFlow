#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "Runtime/MFAppClientFlags.h"
#import "Runtime/MFVerboseLogging.h"

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFAppClientFlagsTests failed: %@", message);
        exit(1);
    }
}

static NSString *MFTestBundleIdentifier(__unused id bundle, __unused SEL selector) {
    return @"com.example.thirdparty";
}

static void MFRunMainLoopBriefly(void) {
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
}

int main(void) {
    @autoreleasepool {
        // Codec: the signature separates "not published" and foreign states
        // from a published "everything off".
        MFAppClientFlags decoded = 99;
        MFAssert(!MFAppClientFlagsDecode(0, &decoded) && decoded == 99,
                 @"an unset name must not decode as published flags");
        MFAssert(!MFAppClientFlagsDecode(MFAppClientFlagVerboseLogging, NULL),
                 @"a state without the signature must not decode");
        MFAssert(MFAppClientFlagsDecode(MFAppClientFlagsEncode(0), &decoded) && decoded == 0,
                 @"published all-off must decode as all-off");
        MFAppClientFlags all = MFAppClientFlagVerboseLogging |
            MFAppClientFlagKeyboardExternalization | MFAppClientFlagBarrage;
        MFAssert(MFAppClientFlagsDecode(MFAppClientFlagsEncode(all), &decoded) && decoded == all,
                 @"all flags must round-trip");

        // Preference defaults match the settings page: verbose and keyboard
        // externalization off, barrage on.
        MFAssert(MFAppClientFlagsFromPreferenceValues(nil, nil, nil) == MFAppClientFlagBarrage,
                 @"missing keys must take the settings defaults");
        MFAssert(MFAppClientFlagsFromPreferenceValues(@YES, @1, @NO) ==
                     (MFAppClientFlagVerboseLogging | MFAppClientFlagKeyboardExternalization),
                 @"explicit values must win over defaults");
        MFAssert(MFAppClientFlagsFromPreferenceValues(@[], @{}, @"0") == 0,
                 @"non-boolean values fall back to defaults, strings parse as booleans");

        // App launch decisions (432): unpublished counts as on.
        MFAssert(MFAppClientFlagsPermit(NO, 0, MFAppClientFlagKeyboardExternalization) &&
                     MFAppClientFlagsPermit(NO, 0, MFAppClientFlagBarrage),
                 @"before SpringBoard publishes, Apps keep installing as before");
        MFAssert(!MFAppClientFlagsPermit(YES, MFAppClientFlagBarrage, MFAppClientFlagKeyboardExternalization) &&
                     MFAppClientFlagsPermit(YES, MFAppClientFlagBarrage, MFAppClientFlagBarrage) &&
                     !MFAppClientFlagsPermit(YES, 0, MFAppClientFlagBarrage),
                 @"published flags decide each switch on its own");

        // Which processes read the published flags instead of the domain.
        MFAssert(!MFAppClientFlagsGovernBundle(nil) && !MFAppClientFlagsGovernBundle(@"") &&
                     !MFAppClientFlagsGovernBundle(@"com.apple.springboard") &&
                     !MFAppClientFlagsGovernBundle(@"com.apple.Preferences") &&
                     MFAppClientFlagsGovernBundle(@"com.tencent.xin") &&
                     MFAppClientFlagsGovernBundle(@"com.apple.mobilesafari"),
                 @"only App bundles other than SpringBoard and Settings read the flags");

        // Real notify(3) publication and read, as SpringBoard and an App do.
        MFAppClientFlags read = 0;
        MFAssert(!MFAppClientFlagsRead(&read),
                 @"nothing is published before SpringBoard publishes");
        MFAssert(MFAppClientFlagsPublish(MFAppClientFlagBarrage) == NOTIFY_STATUS_OK &&
                     MFAppClientFlagsRead(&read) && read == MFAppClientFlagBarrage,
                 @"a reader must see the published flags");
        MFAssert(MFAppClientFlagsPublish(MFAppClientFlagBarrage) == NOTIFY_STATUS_OK &&
                     MFAppClientFlagsRead(&read) && read == MFAppClientFlagBarrage,
                 @"republishing the same flags is idempotent");

        // MFVerboseLogging in a third-party App: reads the flags and follows
        // SpringBoard's later publications.
        Method method = class_getInstanceMethod(NSBundle.class, @selector(bundleIdentifier));
        method_setImplementation(method, (IMP)MFTestBundleIdentifier);
        MFAssert(!MFVerboseLoggingEnabled(),
                 @"verbose logging stays off while the flags say so");
        MFAppClientFlagsPublish(MFAppClientFlagBarrage | MFAppClientFlagVerboseLogging);
        MFRunMainLoopBriefly();
        MFAssert(MFVerboseLoggingEnabled(),
                 @"an App must follow a published verbose switch without relaunch");
        MFAppClientFlagsPublish(0);
        MFRunMainLoopBriefly();
        MFAssert(!MFVerboseLoggingEnabled() && MFAppClientFlagsRead(&read) && read == 0,
                 @"an App must follow verbose being switched off");

        NSLog(@"MFAppClientFlagsTests passed");
    }
    return 0;
}
