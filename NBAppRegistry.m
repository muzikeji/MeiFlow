#import "NBAppRegistry.h"

static NSDictionary<NSString *, NSString *> *NBApplicationNames(void) {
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
NSSet<NSString *> *NBMonitoredSectionIdentifiers(void) {
    static NSSet<NSString *> *sectionIdentifiers;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sectionIdentifiers = [NSSet setWithArray:NBApplicationNames().allKeys];
    });
    return sectionIdentifiers;
}

NSString *NBDisplayNameForSectionIdentifier(NSString *sectionIdentifier) {
    NSString *displayName = NBApplicationNames()[sectionIdentifier];
    return displayName ?: sectionIdentifier;
}

BOOL NBSectionIdentifierHasVerifiedCapture(NSString *sectionIdentifier) {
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
