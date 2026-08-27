#import "Runtime/MFRuntimeSupport.h"

NSString * const MFMeiFlowSupportedOperatingSystemVersion = @"17.1.1";

BOOL MFMeiFlowOperatingSystemVersionIsSupported(
    NSOperatingSystemVersion version
) {
    return version.majorVersion == 17 &&
        version.minorVersion == 1 &&
        version.patchVersion == 1;
}

BOOL MFMeiFlowCurrentOperatingSystemIsSupported(void) {
    return MFMeiFlowOperatingSystemVersionIsSupported(
        NSProcessInfo.processInfo.operatingSystemVersion
    );
}
