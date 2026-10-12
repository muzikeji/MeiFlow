#import "MFAppRegistry.h"
#import "../Runtime/MFConstants.h"

static NSDictionary<NSString *, NSString *> *MFApplicationNames(void) {
    static NSDictionary<NSString *, NSString *> *applicationNames;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        applicationNames = @{
            MF_NS(MF_BUNDLE_ID_WECHAT): @"微信",
            MF_NS(MF_BUNDLE_ID_DOUYIN): @"抖音",
            MF_NS(MF_BUNDLE_ID_DOUYIN_LITE): @"抖音极速版",
            MF_NS(MF_BUNDLE_ID_QQ): @"QQ"
        };
    });
    return applicationNames;
}
NSSet<NSString *> *MFMonitoredSectionIdentifiers(void) {
    static NSSet<NSString *> *sectionIdentifiers;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sectionIdentifiers = [NSSet setWithArray:MFApplicationNames().allKeys];
    });
    return sectionIdentifiers;
}

NSString *MFDisplayNameForSectionIdentifier(NSString *sectionIdentifier) {
    NSString *displayName = MFApplicationNames()[sectionIdentifier];
    return displayName ?: sectionIdentifier;
}
