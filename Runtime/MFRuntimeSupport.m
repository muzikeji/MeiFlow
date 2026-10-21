#import "Runtime/MFRuntimeSupport.h"

// 1.0.2: iOS 16.0 through 17.x. Every private contract the code touches is
// verified by its exact method types at the call site (and carried in two
// generations where 21B91 and 20A380 differ, compat/20A380), so the gate only
// excludes the majors nothing has been inventoried on.
NSString * const MFMeiFlowSupportedOperatingSystemVersion = @"16.0-17.x";

BOOL MFMeiFlowOperatingSystemVersionIsSupported(
    NSOperatingSystemVersion version
) {
    return version.majorVersion == 16 || version.majorVersion == 17;
}

BOOL MFMeiFlowCurrentOperatingSystemIsSupported(void) {
    return MFMeiFlowOperatingSystemVersionIsSupported(
        NSProcessInfo.processInfo.operatingSystemVersion
    );
}
