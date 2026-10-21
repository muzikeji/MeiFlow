#import "MFSmallWindowAppCatalog.h"
#import "../../Runtime/MFConstants.h"

NSString * const MFSmallWindowAppCatalogPreferencesDomain =
    MF_NS(MF_PREFERENCES_DOMAIN);
NSString * const MFSmallWindowAppCatalogPreferenceKey =
    @"SmallWindowAppCatalog";
NSString * const MFSmallWindowAppCatalogChangedNotification =
    MF_NS(MF_PREFERENCES_CHANGED_NOTIFICATION);
NSString * const MFSmallWindowAppCatalogBundleIdentifierKey =
    @"bundleIdentifier";
NSString * const MFSmallWindowAppCatalogDisplayNameKey =
    @"displayName";
NSString * const MFSmallWindowQuickItemAppPrefix = @"app:";
NSString * const MFSmallWindowQuickItemFunctionPrefix = @"function:";
NSUInteger const MFSmallWindowMaximumQuickItemCount = 5;

NSErrorDomain const MFSmallWindowAppCatalogErrorDomain =
    @"com.xcode.meiflow.small-window.app-catalog";

static NSUInteger const MFSmallWindowAppCatalogSchemaVersion = 2;

static NSString *MFSmallWindowTrimmedIdentifier(NSString *identifier) {
    if (![identifier isKindOfClass:NSString.class]) {
        return @"";
    }
    return [identifier stringByTrimmingCharactersInSet:
        NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

NSString *MFSmallWindowAppQuickItemIdentifier(NSString *bundleIdentifier) {
    NSString *normalized = MFSmallWindowTrimmedIdentifier(bundleIdentifier);
    return normalized.length == 0 ? @"" :
        [MFSmallWindowQuickItemAppPrefix stringByAppendingString:normalized];
}

NSString *MFSmallWindowFunctionQuickItemIdentifier(
    NSString *functionIdentifier
) {
    NSString *normalized = MFSmallWindowTrimmedIdentifier(functionIdentifier);
    return normalized.length == 0 ? @"" :
        [MFSmallWindowQuickItemFunctionPrefix stringByAppendingString:normalized];
}

static NSString *MFSmallWindowSuffixForQuickItemIdentifier(
    NSString *quickItemIdentifier,
    NSString *prefix
) {
    NSString *normalized = MFSmallWindowTrimmedIdentifier(quickItemIdentifier);
    if (![normalized hasPrefix:prefix] || normalized.length <= prefix.length) {
        return nil;
    }
    NSString *suffix = MFSmallWindowTrimmedIdentifier(
        [normalized substringFromIndex:prefix.length]);
    return suffix.length == 0 ? nil : suffix;
}

NSString *MFSmallWindowBundleIdentifierFromQuickItemIdentifier(
    NSString *quickItemIdentifier
) {
    return MFSmallWindowSuffixForQuickItemIdentifier(
        quickItemIdentifier, MFSmallWindowQuickItemAppPrefix);
}

NSString *MFSmallWindowFunctionIdentifierFromQuickItemIdentifier(
    NSString *quickItemIdentifier
) {
    return MFSmallWindowSuffixForQuickItemIdentifier(
        quickItemIdentifier, MFSmallWindowQuickItemFunctionPrefix);
}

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
    NSArray<NSString *> *quickItemIdentifiers;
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
                MFSmallWindowAppCatalogBundleIdentifierKey: MF_NS(MF_BUNDLE_ID_WECHAT),
                MFSmallWindowAppCatalogDisplayNameKey: @"微信"
            },
            @{
                MFSmallWindowAppCatalogBundleIdentifierKey:
                    MF_NS(MF_BUNDLE_ID_DOUYIN),
                MFSmallWindowAppCatalogDisplayNameKey: @"抖音"
            },
            @{
                MFSmallWindowAppCatalogBundleIdentifierKey: MF_NS(MF_BUNDLE_ID_QQ),
                MFSmallWindowAppCatalogDisplayNameKey: @"QQ"
            }
        ];
        _quickItemIdentifiers = @[];
        _quickBundleIdentifiers = @[];
        [self reload];
    }
    return self;
}

static NSArray<NSString *> *MFSmallWindowNormalizedStrings(id value) {
    if (![value isKindOfClass:NSArray.class]) {
        return nil;
    }
    NSMutableArray<NSString *> *result = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (id candidate in (NSArray *)value) {
        if (![candidate isKindOfClass:NSString.class]) {
            continue;
        }
        NSString *identifier = MFSmallWindowTrimmedIdentifier(candidate);
        if (identifier.length == 0 || [seen containsObject:identifier]) {
            continue;
        }
        [seen addObject:identifier];
        [result addObject:identifier];
    }
    return [result copy];
}

static NSArray<NSString *> *MFSmallWindowNormalizedQuickItemIdentifiers(
    id value
) {
    NSArray<NSString *> *strings = MFSmallWindowNormalizedStrings(value);
    if (strings == nil) {
        return nil;
    }
    NSMutableArray<NSString *> *result = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (NSString *identifier in strings) {
        NSString *bundleIdentifier =
            MFSmallWindowBundleIdentifierFromQuickItemIdentifier(identifier);
        NSString *functionIdentifier =
            MFSmallWindowFunctionIdentifierFromQuickItemIdentifier(identifier);
        NSString *canonical = bundleIdentifier.length > 0
            ? MFSmallWindowAppQuickItemIdentifier(bundleIdentifier)
            : (functionIdentifier.length > 0
                ? MFSmallWindowFunctionQuickItemIdentifier(functionIdentifier)
                : @"");
        if (canonical.length > 0 && ![seen containsObject:canonical]) {
            [seen addObject:canonical];
            [result addObject:canonical];
        }
    }
    return [result copy];
}

static NSArray<NSString *> *MFSmallWindowQuickItemsForBundleIdentifiers(
    id value
) {
    NSArray<NSString *> *bundles = MFSmallWindowNormalizedStrings(value);
    if (bundles == nil) {
        return nil;
    }
    NSMutableArray<NSString *> *result = [NSMutableArray array];
    for (NSString *bundleIdentifier in bundles) {
        NSString *identifier =
            MFSmallWindowAppQuickItemIdentifier(bundleIdentifier);
        if (identifier.length > 0) {
            [result addObject:identifier];
        }
    }
    return [result copy];
}

- (NSArray<NSString *> *)defaultQuickItemIdentifiers {
    // First launch and factory reset start with no selected apps or functions.
    return @[];
}

- (void)applyQuickItemIdentifiers:(NSArray<NSString *> *)identifiers {
    NSArray<NSString *> *bounded = identifiers;
    if (bounded.count > MFSmallWindowMaximumQuickItemCount) {
        bounded = [bounded subarrayWithRange:NSMakeRange(
            0, MFSmallWindowMaximumQuickItemCount)];
    }
    NSMutableArray<NSString *> *bundles = [NSMutableArray array];
    for (NSString *identifier in bounded) {
        NSString *bundleIdentifier =
            MFSmallWindowBundleIdentifierFromQuickItemIdentifier(identifier);
        if (bundleIdentifier.length > 0) {
            [bundles addObject:bundleIdentifier];
        }
    }
    self.quickItemIdentifiers = bounded ?: @[];
    self.quickBundleIdentifiers = [bundles copy];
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
            if (schemaVersion.unsignedIntegerValue == 2) {
                identifiers = MFSmallWindowNormalizedQuickItemIdentifiers(
                    dictionary[@"quickItemIdentifiers"]);
            } else if (schemaVersion.unsignedIntegerValue == 1) {
                identifiers = MFSmallWindowQuickItemsForBundleIdentifiers(
                    dictionary[@"quickBundleIdentifiers"]);
            }
            if (identifiers != nil) {
                NSNumber *storedRevision = [dictionary[@"revision"]
                    isKindOfClass:NSNumber.class]
                    ? dictionary[@"revision"] : nil;
                revision = storedRevision.longLongValue < 0
                    ? 0 : storedRevision.unsignedIntegerValue;
            }
        }
        [self applyQuickItemIdentifiers:
            identifiers ?: [self defaultQuickItemIdentifiers]];
        self.revision = revision;
        if (identifiers.count > MFSmallWindowMaximumQuickItemCount) {
            // Migrate old six/seven-item shelves once, preserving the first
            // five in their existing order and broadcasting the committed result.
            [self writeQuickItemIdentifiers:self.quickItemIdentifiers error:nil];
        }
    }
}

- (BOOL)isQuickItemIdentifierEnabled:(NSString *)quickItemIdentifier {
    NSArray<NSString *> *single =
        MFSmallWindowNormalizedQuickItemIdentifiers(
            @[quickItemIdentifier ?: @""]);
    if (single.count == 0) {
        return NO;
    }
    @synchronized (self) {
        return [self.quickItemIdentifiers containsObject:single.firstObject];
    }
}

- (NSError *)errorWithCode:(MFSmallWindowAppCatalogErrorCode)code
               description:(NSString *)description {
    return [NSError errorWithDomain:MFSmallWindowAppCatalogErrorDomain
                               code:code
                           userInfo:@{
        NSLocalizedDescriptionKey: description ?: @"快捷项目录错误。"
    }];
}

- (BOOL)writeQuickItemIdentifiers:(NSArray<NSString *> *)identifiers
                             error:(NSError **)error {
    NSUInteger nextRevision = self.revision == NSUIntegerMax
        ? NSUIntegerMax : self.revision + 1;
    NSMutableArray<NSString *> *bundles = [NSMutableArray array];
    for (NSString *identifier in identifiers) {
        NSString *bundleIdentifier =
            MFSmallWindowBundleIdentifierFromQuickItemIdentifier(identifier);
        if (bundleIdentifier.length > 0) {
            [bundles addObject:bundleIdentifier];
        }
    }
    NSDictionary *dictionary = @{
        @"schemaVersion": @(MFSmallWindowAppCatalogSchemaVersion),
        @"quickItemIdentifiers": identifiers,
        @"quickBundleIdentifiers": [bundles copy],
        @"revision": @(nextRevision)
    };
    if (![self.storage writeCatalogValue:dictionary
                    forPreferencesDomain:self.preferencesDomain
                                   error:error]) {
        return NO;
    }
    [self applyQuickItemIdentifiers:identifiers];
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

- (BOOL)setQuickItemIdentifier:(NSString *)quickItemIdentifier
                        enabled:(BOOL)enabled
                          error:(NSError **)error {
    NSArray<NSString *> *single =
        MFSmallWindowNormalizedQuickItemIdentifiers(
            @[quickItemIdentifier ?: @""]);
    if (single.count == 0) {
        if (error != NULL) {
            *error = [self errorWithCode:
                MFSmallWindowAppCatalogErrorInvalidQuickItemIdentifier
                             description:@"快捷项标识无效。"];
        }
        return NO;
    }
    NSString *normalizedIdentifier = single.firstObject;
    @synchronized (self) {
        [self reload];
        NSMutableArray<NSString *> *mutable =
            [self.quickItemIdentifiers mutableCopy];
        BOOL contains = [mutable containsObject:normalizedIdentifier];
        if (enabled && !contains) {
            if (mutable.count >= MFSmallWindowMaximumQuickItemCount) {
                if (error != NULL) {
                    *error = [self errorWithCode:
                        MFSmallWindowAppCatalogErrorMaximumQuickItemsReached
                                     description:
                        @"快捷项最多添加 5 个，底角与熊猫使用相同列表。"];
                }
                return NO;
            }
            [mutable addObject:normalizedIdentifier];
        } else if (!enabled && contains) {
            [mutable removeObject:normalizedIdentifier];
        } else {
            return YES;
        }
        return [self writeQuickItemIdentifiers:[mutable copy] error:error];
    }
}

- (BOOL)replaceQuickItemIdentifiers:(NSArray<NSString *> *)quickItemIdentifiers
                               error:(NSError **)error {
    NSArray<NSString *> *normalizedStrings =
        MFSmallWindowNormalizedStrings(quickItemIdentifiers);
    NSArray<NSString *> *normalized =
        MFSmallWindowNormalizedQuickItemIdentifiers(quickItemIdentifiers);
    BOOL containsInvalidIdentifier = normalizedStrings == nil ||
        normalized == nil;
    for (NSString *identifier in normalizedStrings ?: @[]) {
        if (MFSmallWindowBundleIdentifierFromQuickItemIdentifier(identifier) ==
                nil &&
            MFSmallWindowFunctionIdentifierFromQuickItemIdentifier(identifier) ==
                nil) {
            containsInvalidIdentifier = YES;
            break;
        }
    }
    if (containsInvalidIdentifier) {
        if (error != NULL) {
            *error = [self errorWithCode:
                MFSmallWindowAppCatalogErrorInvalidQuickItemIdentifier
                             description:@"快捷项列表包含无效标识。"];
        }
        return NO;
    }
    if (normalized.count > MFSmallWindowMaximumQuickItemCount) {
        if (error != NULL) {
            *error = [self errorWithCode:
                MFSmallWindowAppCatalogErrorMaximumQuickItemsReached
                             description:@"快捷项最多添加 5 个，底角与熊猫使用相同列表。"];
        }
        return NO;
    }
    @synchronized (self) {
        [self reload];
        if ([normalized isEqualToArray:self.quickItemIdentifiers]) {
            return YES;
        }
        return [self writeQuickItemIdentifiers:normalized error:error];
    }
}

- (BOOL)isBundleIdentifierEnabled:(NSString *)bundleIdentifier {
    return [self isQuickItemIdentifierEnabled:
        MFSmallWindowAppQuickItemIdentifier(bundleIdentifier)];
}

- (BOOL)setBundleIdentifier:(NSString *)bundleIdentifier
                    enabled:(BOOL)enabled
                      error:(NSError **)error {
    return [self setQuickItemIdentifier:
        MFSmallWindowAppQuickItemIdentifier(bundleIdentifier)
                                   enabled:enabled
                                     error:error];
}

- (BOOL)replaceQuickBundleIdentifiers:(NSArray<NSString *> *)bundleIdentifiers
                                 error:(NSError **)error {
    NSArray<NSString *> *newAppItems =
        MFSmallWindowQuickItemsForBundleIdentifiers(bundleIdentifiers) ?: @[];
    @synchronized (self) {
        [self reload];
        NSMutableArray<NSString *> *replacement = [NSMutableArray array];
        NSUInteger appIndex = 0;
        for (NSString *existing in self.quickItemIdentifiers) {
            if (MFSmallWindowBundleIdentifierFromQuickItemIdentifier(existing) !=
                    nil) {
                if (appIndex < newAppItems.count) {
                    [replacement addObject:newAppItems[appIndex]];
                    appIndex += 1;
                }
            } else {
                [replacement addObject:existing];
            }
        }
        while (appIndex < newAppItems.count) {
            [replacement addObject:newAppItems[appIndex]];
            appIndex += 1;
        }
        return [self replaceQuickItemIdentifiers:replacement error:error];
    }
}

@end
