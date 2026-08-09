#import "MFSmallWindowAppCatalog.h"

NSString * const MFSmallWindowAppCatalogPreferencesDomain =
    @"com.xcode.meiflow";
NSString * const MFSmallWindowAppCatalogPreferenceKey =
    @"SmallWindowAppCatalog";
NSString * const MFSmallWindowAppCatalogChangedNotification =
    @"com.xcode.meiflow/preferences.changed";
NSString * const MFSmallWindowAppCatalogBundleIdentifierKey =
    @"bundleIdentifier";
NSString * const MFSmallWindowAppCatalogDisplayNameKey =
    @"displayName";

NSErrorDomain const MFSmallWindowAppCatalogErrorDomain =
    @"com.xcode.meiflow.small-window.app-catalog";

static NSUInteger const MFSmallWindowAppCatalogSchemaVersion = 1;

@interface MFSmallWindowCFPreferencesCatalogStorage : NSObject
    <MFSmallWindowAppCatalogStoring>
@end

@implementation MFSmallWindowCFPreferencesCatalogStorage

- (id)catalogValueForPreferencesDomain:(NSString *)preferencesDomain {
    CFStringRef domain = (__bridge CFStringRef)preferencesDomain;
    CFPreferencesAppSynchronize(domain);
    CFPropertyListRef copiedValue = CFPreferencesCopyAppValue(
        (__bridge CFStringRef)MFSmallWindowAppCatalogPreferenceKey,
        domain
    );
    return copiedValue == NULL ? nil : CFBridgingRelease(copiedValue);
}

- (BOOL)writeCatalogValue:(NSDictionary<NSString *, id> *)catalogValue
      forPreferencesDomain:(NSString *)preferencesDomain
                     error:(NSError **)error {
    CFStringRef domain = (__bridge CFStringRef)preferencesDomain;
    CFPreferencesSetAppValue(
        (__bridge CFStringRef)MFSmallWindowAppCatalogPreferenceKey,
        (__bridge CFPropertyListRef)catalogValue,
        domain
    );
    BOOL synchronized = CFPreferencesAppSynchronize(domain);
    if (!synchronized && error != NULL) {
        *error = [NSError
            errorWithDomain:MFSmallWindowAppCatalogErrorDomain
                       code:MFSmallWindowAppCatalogErrorSynchronizeFailed
                   userInfo:@{
                       NSLocalizedDescriptionKey:
                           @"Unable to synchronize the small-window app catalog."
                   }];
    }
    return synchronized;
}

@end

@interface MFSmallWindowAppCatalog ()

@property (nonatomic, copy) NSString *preferencesDomain;
@property (nonatomic, copy, nullable) NSString *notificationName;
@property (nonatomic, strong) id<MFSmallWindowAppCatalogStoring> storage;
@property (nonatomic, copy, readwrite)
    NSArray<NSDictionary<NSString *, NSString *> *> *knownApplications;
@property (nonatomic, copy, readwrite)
    NSArray<NSString *> *quickBundleIdentifiers;
@property (nonatomic, assign, readwrite) NSUInteger revision;

@end

@implementation MFSmallWindowAppCatalog

+ (instancetype)sharedCatalog {
    static MFSmallWindowAppCatalog *catalog;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        catalog = [[self alloc]
            initWithPreferencesDomain:MFSmallWindowAppCatalogPreferencesDomain
                     notificationName:MFSmallWindowAppCatalogChangedNotification];
    });
    return catalog;
}

- (instancetype)init {
    return [self
        initWithPreferencesDomain:MFSmallWindowAppCatalogPreferencesDomain
                 notificationName:MFSmallWindowAppCatalogChangedNotification];
}

- (instancetype)initWithPreferencesDomain:(NSString *)preferencesDomain
                          notificationName:(nullable NSString *)notificationName {
    return [self initWithPreferencesDomain:preferencesDomain
                          notificationName:notificationName
                                   storage:
        [MFSmallWindowCFPreferencesCatalogStorage new]];
}

- (instancetype)initWithPreferencesDomain:(NSString *)preferencesDomain
                          notificationName:(nullable NSString *)notificationName
                                   storage:(id<MFSmallWindowAppCatalogStoring>)storage {
    self = [super init];
    if (self != nil) {
        _preferencesDomain = [preferencesDomain copy];
        _notificationName = [notificationName copy];
        _storage = storage;
        _knownApplications = @[
            @{
                MFSmallWindowAppCatalogBundleIdentifierKey: @"com.tencent.xin",
                MFSmallWindowAppCatalogDisplayNameKey: @"微信"
            },
            @{
                MFSmallWindowAppCatalogBundleIdentifierKey:
                    @"com.ss.iphone.ugc.Aweme",
                MFSmallWindowAppCatalogDisplayNameKey: @"抖音"
            },
            @{
                MFSmallWindowAppCatalogBundleIdentifierKey: @"com.tencent.mqq",
                MFSmallWindowAppCatalogDisplayNameKey: @"QQ"
            }
        ];
        _quickBundleIdentifiers = @[];
        [self reload];
    }
    return self;
}

static NSArray<NSString *> *MFSmallWindowNormalizedBundleIdentifiers(
    id value
) {
    if (![value isKindOfClass:NSArray.class]) {
        return nil;
    }
    NSMutableArray<NSString *> *result = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    NSCharacterSet *whitespace = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    for (id candidate in (NSArray *)value) {
        if (![candidate isKindOfClass:NSString.class]) {
            continue;
        }
        NSString *identifier = [(NSString *)candidate
            stringByTrimmingCharactersInSet:whitespace];
        if (identifier.length == 0 || [seen containsObject:identifier]) {
            continue;
        }
        [seen addObject:identifier];
        [result addObject:identifier];
    }
    return [result copy];
}

- (NSArray<NSString *> *)defaultBundleIdentifiers {
    NSMutableArray<NSString *> *identifiers = [NSMutableArray array];
    for (NSDictionary<NSString *, NSString *> *application
            in self.knownApplications) {
        NSString *identifier =
            application[MFSmallWindowAppCatalogBundleIdentifierKey];
        if (identifier.length > 0) {
            [identifiers addObject:identifier];
        }
    }
    return [identifiers copy];
}

- (void)reload {
    @synchronized (self) {
        id value = [self.storage catalogValueForPreferencesDomain:
            self.preferencesDomain];
        NSArray<NSString *> *identifiers = nil;
        NSUInteger revision = 0;
        if ([value isKindOfClass:NSDictionary.class]) {
            NSDictionary *dictionary = value;
            NSNumber *schemaVersion = [dictionary[@"schemaVersion"]
                isKindOfClass:NSNumber.class]
                ? dictionary[@"schemaVersion"] : nil;
            if (schemaVersion.unsignedIntegerValue ==
                    MFSmallWindowAppCatalogSchemaVersion) {
                identifiers = MFSmallWindowNormalizedBundleIdentifiers(
                    dictionary[@"quickBundleIdentifiers"]
                );
                NSNumber *storedRevision = [dictionary[@"revision"]
                    isKindOfClass:NSNumber.class]
                    ? dictionary[@"revision"] : nil;
                revision = storedRevision.longLongValue < 0
                    ? 0 : storedRevision.unsignedIntegerValue;
            }
        }
        self.quickBundleIdentifiers = identifiers ?: [self defaultBundleIdentifiers];
        self.revision = revision;
    }
}

- (BOOL)isBundleIdentifierEnabled:(NSString *)bundleIdentifier {
    if (bundleIdentifier.length == 0) {
        return NO;
    }
    @synchronized (self) {
        return [self.quickBundleIdentifiers containsObject:bundleIdentifier];
    }
}

- (BOOL)setBundleIdentifier:(NSString *)bundleIdentifier
                    enabled:(BOOL)enabled
                      error:(NSError **)error {
    NSArray<NSString *> *single = MFSmallWindowNormalizedBundleIdentifiers(
        @[bundleIdentifier ?: @""]
    );
    if (single.count == 0) {
        return YES;
    }
    NSString *normalizedIdentifier = single.firstObject;
    NSArray<NSString *> *updated = nil;
    @synchronized (self) {
        NSMutableArray<NSString *> *mutable =
            [self.quickBundleIdentifiers mutableCopy];
        BOOL contains = [mutable containsObject:normalizedIdentifier];
        if (enabled && !contains) {
            [mutable addObject:normalizedIdentifier];
        } else if (!enabled && contains) {
            [mutable removeObject:normalizedIdentifier];
        }
        updated = [mutable copy];
        // `@synchronized` is recursive. Keep the replace inside this critical
        // section so two writers using the same catalog instance cannot lose
        // one another's toggle updates between read and whole-dictionary write.
        return [self replaceQuickBundleIdentifiers:updated error:error];
    }
}

- (BOOL)replaceQuickBundleIdentifiers:(NSArray<NSString *> *)bundleIdentifiers
                                 error:(NSError **)error {
    NSArray<NSString *> *normalized =
        MFSmallWindowNormalizedBundleIdentifiers(bundleIdentifiers) ?: @[];
    @synchronized (self) {
        // Refresh before calculating the next revision so a Settings process
        // never blindly writes an older revision cached by another reader.
        [self reload];
        if ([normalized isEqualToArray:self.quickBundleIdentifiers]) {
            return YES;
        }
        NSUInteger nextRevision = self.revision == NSUIntegerMax
            ? NSUIntegerMax : self.revision + 1;
        NSDictionary *dictionary = @{
            @"schemaVersion": @(MFSmallWindowAppCatalogSchemaVersion),
            @"quickBundleIdentifiers": normalized,
            @"revision": @(nextRevision)
        };
        if (![self.storage writeCatalogValue:dictionary
                        forPreferencesDomain:self.preferencesDomain
                                       error:error]) {
            return NO;
        }
        self.quickBundleIdentifiers = normalized;
        self.revision = nextRevision;
        if (self.notificationName.length > 0) {
            CFNotificationCenterPostNotification(
                CFNotificationCenterGetDarwinNotifyCenter(),
                (__bridge CFStringRef)self.notificationName,
                NULL,
                NULL,
                true
            );
        }
        return YES;
    }
}

@end
