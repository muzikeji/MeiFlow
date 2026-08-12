#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const MFSmallWindowAppCatalogPreferencesDomain;
FOUNDATION_EXPORT NSString * const MFSmallWindowAppCatalogPreferenceKey;
FOUNDATION_EXPORT NSString * const MFSmallWindowAppCatalogChangedNotification;
FOUNDATION_EXPORT NSString * const MFSmallWindowAppCatalogBundleIdentifierKey;
FOUNDATION_EXPORT NSString * const MFSmallWindowAppCatalogDisplayNameKey;
FOUNDATION_EXPORT NSString * const MFSmallWindowQuickItemAppPrefix;
FOUNDATION_EXPORT NSString * const MFSmallWindowQuickItemFunctionPrefix;
FOUNDATION_EXPORT NSUInteger const MFSmallWindowMaximumQuickItemCount;

FOUNDATION_EXPORT NSString *MFSmallWindowAppQuickItemIdentifier(
    NSString *bundleIdentifier
);
FOUNDATION_EXPORT NSString *MFSmallWindowFunctionQuickItemIdentifier(
    NSString *functionIdentifier
);
FOUNDATION_EXPORT NSString * _Nullable
MFSmallWindowBundleIdentifierFromQuickItemIdentifier(
    NSString *quickItemIdentifier
);
FOUNDATION_EXPORT NSString * _Nullable
MFSmallWindowFunctionIdentifierFromQuickItemIdentifier(
    NSString *quickItemIdentifier
);

FOUNDATION_EXPORT NSErrorDomain const MFSmallWindowAppCatalogErrorDomain;

typedef NS_ERROR_ENUM(MFSmallWindowAppCatalogErrorDomain,
                      MFSmallWindowAppCatalogErrorCode) {
    MFSmallWindowAppCatalogErrorSynchronizeFailed = 1,
    MFSmallWindowAppCatalogErrorMaximumQuickItemsReached,
    MFSmallWindowAppCatalogErrorInvalidQuickItemIdentifier,
};

@protocol MFSmallWindowAppCatalogStoring <NSObject>

- (nullable id)catalogValueForPreferencesDomain:(NSString *)preferencesDomain;
- (BOOL)writeCatalogValue:(NSDictionary<NSString *, id> *)catalogValue
      forPreferencesDomain:(NSString *)preferencesDomain
                     error:(NSError * _Nullable * _Nullable)error;

@end

/// Shared, Foundation-only source of truth for ordered launcher shortcuts.
///
/// Production uses one dictionary under the `com.xcode.meiflow` preferences
/// domain. Schema 2 stores typed `quickItemIdentifiers` (`app:` or
/// `function:`), a downgrade diagnostic `quickBundleIdentifiers`, and a
/// monotonic `revision`. Schema 1 app-only dictionaries migrate in memory on
/// reload and are rewritten on the next mutation. An explicitly empty quick
/// list is valid and is not replaced by defaults.
@interface MFSmallWindowAppCatalog : NSObject

@property (nonatomic, copy, readonly)
    NSArray<NSDictionary<NSString *, NSString *> *> *knownApplications;
@property (nonatomic, copy, readonly)
    NSArray<NSString *> *quickItemIdentifiers;
/// Compatibility view containing only App bundle identifiers, in the same
/// relative order as their typed entries.
@property (nonatomic, copy, readonly)
    NSArray<NSString *> *quickBundleIdentifiers;
@property (nonatomic, assign, readonly) NSUInteger revision;

+ (instancetype)sharedCatalog;

- (instancetype)init;
- (instancetype)initWithPreferencesDomain:(NSString *)preferencesDomain
                          notificationName:(nullable NSString *)notificationName;

/// Test/alternate-process seam. Production callers must use the initializer
/// above, which keeps the existing CFPreferences storage contract.
- (instancetype)initWithPreferencesDomain:(NSString *)preferencesDomain
                          notificationName:(nullable NSString *)notificationName
                                   storage:(id<MFSmallWindowAppCatalogStoring>)storage
    NS_DESIGNATED_INITIALIZER;

/// Re-reads and normalizes the current dictionary from preferences.
- (void)reload;

- (BOOL)isQuickItemIdentifierEnabled:(NSString *)quickItemIdentifier;
- (BOOL)setQuickItemIdentifier:(NSString *)quickItemIdentifier
                        enabled:(BOOL)enabled
                          error:(NSError * _Nullable * _Nullable)error;

/// Replaces the complete mixed App/Function order in one write. The maximum is
/// enforced here, not by UI callers, so the fan and every editor share one
/// boundary.
- (BOOL)replaceQuickItemIdentifiers:(NSArray<NSString *> *)quickItemIdentifiers
                               error:(NSError * _Nullable * _Nullable)error;

- (BOOL)isBundleIdentifierEnabled:(NSString *)bundleIdentifier;
- (BOOL)setBundleIdentifier:(NSString *)bundleIdentifier
                    enabled:(BOOL)enabled
                      error:(NSError * _Nullable * _Nullable)error;

/// App-only compatibility mutation. Existing Function entries are preserved;
/// App entries are replaced in their existing slots and any remainder is
/// appended. Empty is valid.
- (BOOL)replaceQuickBundleIdentifiers:(NSArray<NSString *> *)bundleIdentifiers
                                 error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
