#import "MFBarragePreferences.h"
#import "../Runtime/MFPreferences.h"

#import "../Runtime/MFConstants.h"

NSNotificationName const MFBarragePreferencesDidReloadNotification =
    @"com.xcode.meiflow.barrage-preferences.did-reload";

static NSString *const MFBarrageSourceKeyPrefix = @"BarrageSource.";

@interface MFBarragePreferences ()
@property (nonatomic, copy) NSString *domain;
@property (nonatomic, copy) NSDictionary<NSString *, id> *values;
@property (nonatomic, assign, readwrite) NSUInteger reloadCount;
@end


@implementation MFBarragePreferences

+ (instancetype)sharedPreferences {
    static MFBarragePreferences *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[self alloc] initWithDomain:MF_NS(MF_PREFERENCES_DOMAIN)];
        // The dylib's one preferences.changed observer (audit D18) re-posts on
        // the main thread; the cache reloads there as before.
        MFPreferencesStartObservingChanges();
        [NSNotificationCenter.defaultCenter addObserver:shared selector:@selector(reload)
                                                   name:MFPreferencesDidChangeNotification object:nil];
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
    MFPreferencesSynchronizeDomain(self.domain);
    NSDictionary *all = MFPreferencesCopyAllInDomain(self.domain);
    NSMutableDictionary<NSString *, id> *values = [NSMutableDictionary dictionary];
    for (id key in all) {
        // The small-window switch rides along: a tap can only open a window
        // while it is on (2026-11-25 audit B40).
        if (![key isKindOfClass:NSString.class] ||
            (![key hasPrefix:@"Barrage"] && ![key isEqualToString:@"SmallWindowEnabled"])) continue;
        id value = all[key];
        if ([value isKindOfClass:NSString.class] || [value isKindOfClass:NSNumber.class]) values[key] = value;
    }
    @synchronized (self) {
        self.values = values;
        self.reloadCount += 1;
    }
    [NSNotificationCenter.defaultCenter postNotificationName:MFBarragePreferencesDidReloadNotification object:self];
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
    // What the App's overlay acts on: with small windows off SpringBoard
    // would drop the tap, so the label must not take it from the App (B40).
    configuration[@"BarrageTapOpenEnabled"] = @(self.tapOpenEnabled &&
        [self boolForPreference:@"SmallWindowEnabled" defaultValue:YES]);
    return [configuration copy];
}

@end
