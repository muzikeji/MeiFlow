#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const MFSmallWindowAppCatalogPreferencesDomain;
FOUNDATION_EXPORT NSString * const MFSmallWindowAppCatalogPreferenceKey;
FOUNDATION_EXPORT NSString * const MFSmallWindowAppCatalogChangedNotification;
FOUNDATION_EXPORT NSString * const MFSmallWindowAppCatalogBundleIdentifierKey;
FOUNDATION_EXPORT NSString * const MFSmallWindowAppCatalogDisplayNameKey;

FOUNDATION_EXPORT NSErrorDomain const MFSmallWindowAppCatalogErrorDomain;

typedef NS_ERROR_ENUM(MFSmallWindowAppCatalogErrorDomain,
                      MFSmallWindowAppCatalogErrorCode) {
    MFSmallWindowAppCatalogErrorSynchronizeFailed = 1,
};

@protocol MFSmallWindowAppCatalogStoring <NSObject>

- (nullable id)catalogValueForPreferencesDomain:(NSString *)preferencesDomain;
- (BOOL)writeCatalogValue:(NSDictionary<NSString *, id> *)catalogValue
      forPreferencesDomain:(NSString *)preferencesDomain
                     error:(NSError * _Nullable * _Nullable)error;

@end

/// Shared, Foundation-only source of truth for the small-window quick apps.
///
/// Production uses one dictionary under the `com.xcode.meiflow` preferences
/// domain. The dictionary contains only `schemaVersion`,
/// `quickBundleIdentifiers`, and `revision`. An explicitly empty quick list is
/// valid and is not replaced by defaults.
@interface MFSmallWindowAppCatalog : NSObject

@property (nonatomic, copy, readonly)
    NSArray<NSDictionary<NSString *, NSString *> *> *knownApplications;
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

- (BOOL)isBundleIdentifierEnabled:(NSString *)bundleIdentifier;
- (BOOL)setBundleIdentifier:(NSString *)bundleIdentifier
                    enabled:(BOOL)enabled
                      error:(NSError * _Nullable * _Nullable)error;

/// Replaces the whole ordered list in one preferences write. Empty is valid;
/// duplicate and blank identifiers are removed while first-seen order remains.
- (BOOL)replaceQuickBundleIdentifiers:(NSArray<NSString *> *)bundleIdentifiers
                                 error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
