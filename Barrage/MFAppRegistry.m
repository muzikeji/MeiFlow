#import "MFAppRegistry.h"

static NSDictionary<NSString *, NSString *> *MFApplicationNames(void) {
    static NSDictionary<NSString *, NSString *> *applicationNames;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        applicationNames = @{
            @"com.tencent.xin": @"微信",
            @"com.ss.iphone.ugc.Aweme": @"抖音",
            @"com.ss.iphone.ugc.aweme.lite": @"抖音极速版",
            @"com.tencent.mqq": @"QQ"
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

BOOL MFSectionIdentifierHasVerifiedCapture(NSString *sectionIdentifier) {
    static NSSet<NSString *> *verifiedSectionIdentifiers;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        verifiedSectionIdentifiers = [NSSet setWithArray:@[
            @"com.tencent.xin",
            @"com.ss.iphone.ugc.Aweme",
            @"com.ss.iphone.ugc.aweme.lite"
        ]];
    });
    return [verifiedSectionIdentifiers containsObject:sectionIdentifier];
}
