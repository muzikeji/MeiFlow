#import "MFBarragePreferences.h"

#import "../Runtime/MFConstants.h"

static NSString *const MFBarragePreferencesChangedNotification = @"com.xcode.meiflow/preferences.changed";
static NSString *const MFBarrageSourceKeyPrefix = @"BarrageSource.";

@interface MFBarragePreferences ()
@property (nonatomic, copy) NSString *domain;
@property (nonatomic, copy) NSDictionary<NSString *, id> *values;
@property (nonatomic, assign, readwrite) NSUInteger reloadCount;
@end

static void MFBarragePreferencesChanged(__unused CFNotificationCenterRef center, void *observer,
                                        __unused CFNotificationName name, __unused const void *object,
                                        __unused CFDictionaryRef userInfo) {
    MFBarragePreferences *preferences = (__bridge MFBarragePreferences *)observer;
    dispatch_async(dispatch_get_main_queue(), ^{ [preferences reload]; });
}

@implementation MFBarragePreferences

+ (instancetype)sharedPreferences {
    static MFBarragePreferences *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[self alloc] initWithDomain:MF_NS(MF_PREFERENCES_DOMAIN)];
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        (__bridge const void *)shared, MFBarragePreferencesChanged,
                                        (__bridge CFStringRef)MFBarragePreferencesChangedNotification,
                                        NULL, CFNotificationSuspensionBehaviorCoalesce);
    });
    return shared;
}

- (instancetype)initWithDomain:(NSString *)domain {
    self = [super init];
    if (self != nil) {
        _domain = [domain copy] ?: @"";
        _values = @{};
        [self reload];
    }
    return self;
}

// Every Barrage* key of the domain, in one cfprefsd round trip.
- (void)reload {
    CFStringRef domain = (__bridge CFStringRef)self.domain;
    CFPreferencesAppSynchronize(domain);
    NSDictionary *all = CFBridgingRelease(CFPreferencesCopyMultiple(NULL, domain,
        kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
    NSMutableDictionary<NSString *, id> *values = [NSMutableDictionary dictionary];
    for (id key in all) {
        if (![key isKindOfClass:NSString.class] || ![key hasPrefix:@"Barrage"]) continue;
        id value = all[key];
        if ([value isKindOfClass:NSString.class] || [value isKindOfClass:NSNumber.class]) values[key] = value;
    }
    @synchronized (self) {
        self.values = values;
        self.reloadCount += 1;
    }
}

- (id)valueForPreference:(NSString *)key {
    @synchronized (self) {
        return self.values[key];
    }
}

- (BOOL)boolForPreference:(NSString *)key defaultValue:(BOOL)defaultValue {
    id value = [self valueForPreference:key];
    return [value respondsToSelector:@selector(boolValue)] ? [value boolValue] : defaultValue;
}

- (BOOL)enabled {
    return [self boolForPreference:@"BarrageEnabled" defaultValue:YES];
}

- (BOOL)hidesWhenCaptured {
    return [self boolForPreference:@"BarrageHideWhenCaptured" defaultValue:YES];
}

- (BOOL)tapOpenEnabled {
    return [self boolForPreference:@"BarrageTapOpenEnabled" defaultValue:YES];
}

- (MFBarrageDisplayFormat)displayFormat {
    return MFBarrageDisplayFormatFromPreference([self valueForPreference:@"BarrageDisplayFormat"]);
}

- (NSUInteger)maximumCharacters {
    return MFBarrageClampedMaximumCharacters([self valueForPreference:@"BarrageMaximumCharacters"]);
}

- (BOOL)sourceEnabledForSectionIdentifier:(NSString *)sectionIdentifier {
    if (sectionIdentifier.length == 0) return NO;
    return [self boolForPreference:[MFBarrageSourceKeyPrefix stringByAppendingString:sectionIdentifier]
                      defaultValue:YES];
}

- (NSDictionary<NSString *, id> *)renderingConfiguration {
    NSMutableDictionary<NSString *, id> *configuration = [NSMutableDictionary dictionary];
    for (NSString *key in @[@"BarrageLaneCount", @"BarrageSpeedMode", @"BarrageColorMode",
                            @"BarrageHeightPercent", @"BarrageMaximumCharacters",
                            @"BarrageMaximumWidthRatio"]) {
        id value = [self valueForPreference:key];
        if (value != nil) configuration[key] = value;
    }
    configuration[@"BarrageHideWhenCaptured"] = @(self.hidesWhenCaptured);
    configuration[@"BarrageTapOpenEnabled"] = @(self.tapOpenEnabled);
    return [configuration copy];
}

@end
