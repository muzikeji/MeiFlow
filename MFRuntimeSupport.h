#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const MFMeiFlowSupportedOperatingSystemVersion;

FOUNDATION_EXPORT BOOL MFMeiFlowOperatingSystemVersionIsSupported(
    NSOperatingSystemVersion version
);
FOUNDATION_EXPORT BOOL MFMeiFlowCurrentOperatingSystemIsSupported(void);

NS_ASSUME_NONNULL_END
