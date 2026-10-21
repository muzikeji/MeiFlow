#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdio.h>

#import "../Runtime/MFRuntimeSupport.h"

int main(void) {
    @autoreleasepool {
        // 1.0.2: the two inventoried builds (21B91, 20A380) and the rest of
        // their majors; 15 and 18 are not inventoried.
        assert(MFMeiFlowOperatingSystemVersionIsSupported(
            (NSOperatingSystemVersion){17, 1, 1}
        ));
        assert(MFMeiFlowOperatingSystemVersionIsSupported(
            (NSOperatingSystemVersion){16, 0, 2}
        ));
        assert(MFMeiFlowOperatingSystemVersionIsSupported(
            (NSOperatingSystemVersion){16, 7, 10}
        ));
        assert(MFMeiFlowOperatingSystemVersionIsSupported(
            (NSOperatingSystemVersion){17, 0, 0}
        ));
        assert(!MFMeiFlowOperatingSystemVersionIsSupported(
            (NSOperatingSystemVersion){15, 8, 3}
        ));
        assert(!MFMeiFlowOperatingSystemVersionIsSupported(
            (NSOperatingSystemVersion){18, 0, 0}
        ));
        assert([MFMeiFlowSupportedOperatingSystemVersion
            isEqualToString:@"16.0-17.x"]);
    }
    puts("MFRuntimeSupportTests passed");
    return 0;
}
