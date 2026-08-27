#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdio.h>

#import "../Runtime/MFRuntimeSupport.h"

int main(void) {
    @autoreleasepool {
        assert(MFMeiFlowOperatingSystemVersionIsSupported(
            (NSOperatingSystemVersion){17, 1, 1}
        ));
        assert(!MFMeiFlowOperatingSystemVersionIsSupported(
            (NSOperatingSystemVersion){17, 1, 0}
        ));
        assert(!MFMeiFlowOperatingSystemVersionIsSupported(
            (NSOperatingSystemVersion){17, 1, 2}
        ));
        assert(!MFMeiFlowOperatingSystemVersionIsSupported(
            (NSOperatingSystemVersion){16, 7, 10}
        ));
        assert(!MFMeiFlowOperatingSystemVersionIsSupported(
            (NSOperatingSystemVersion){18, 0, 0}
        ));
        assert([MFMeiFlowSupportedOperatingSystemVersion
            isEqualToString:@"17.1.1"]);
    }
    puts("MFRuntimeSupportTests passed");
    return 0;
}
