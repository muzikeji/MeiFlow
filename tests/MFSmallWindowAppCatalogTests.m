#import "../SmallWindow/Interaction/MFSmallWindowAppCatalog.h"

#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdio.h>

@interface MFMemoryCatalogStorage : NSObject
    <MFSmallWindowAppCatalogStoring>
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *values;
@end

@implementation MFMemoryCatalogStorage

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _values = [NSMutableDictionary dictionary];
    }
    return self;
}

- (id)catalogValueForPreferencesDomain:(NSString *)preferencesDomain {
    return self.values[preferencesDomain];
}

- (BOOL)writeCatalogValue:(NSDictionary<NSString *,id> *)catalogValue
      forPreferencesDomain:(NSString *)preferencesDomain
                     error:(NSError **)error {
    (void)error;
    self.values[preferencesDomain] = [catalogValue copy];
    return YES;
}

@end

int main(void) {
    @autoreleasepool {
        NSString *domain = [@"com.xcode.meiflow.tests.app-catalog."
            stringByAppendingString:NSUUID.UUID.UUIDString];
        MFMemoryCatalogStorage *storage = [MFMemoryCatalogStorage new];

        MFSmallWindowAppCatalog *catalog = [[MFSmallWindowAppCatalog alloc]
            initWithPreferencesDomain:domain
                     notificationName:nil
                              storage:storage];
        assert(catalog.revision == 0);
        assert(catalog.quickItemIdentifiers.count == 0);
        assert(catalog.quickBundleIdentifiers.count == 0);
        assert(catalog.knownApplications.count == 3);

        NSError *error = nil;
        assert(([catalog replaceQuickBundleIdentifiers:@[
            @" app.first ",
            @"app.first",
            @"",
            @"app.second",
            @"app.first"
        ] error:&error]));
        assert(error == nil);
        assert(catalog.revision == 1);
        assert(([catalog.quickBundleIdentifiers isEqualToArray:@[
            @"app.first", @"app.second"
        ]]));

        NSDictionary<NSString *, id> *stored = storage.values[domain];
        assert(stored.count == 4);
        assert([stored[@"schemaVersion"] unsignedIntegerValue] == 2);
        assert([stored[@"revision"] unsignedIntegerValue] == 1);
        assert(([stored[@"quickItemIdentifiers"] isEqualToArray:@[
            @"app:app.first", @"app:app.second"
        ]]));
        assert(([stored[@"quickBundleIdentifiers"] isEqualToArray:@[
            @"app.first", @"app.second"
        ]]));

        // Equivalent normalized input is a no-op and does not bump revision.
        assert(([catalog replaceQuickBundleIdentifiers:@[
            @"app.first", @"app.second", @"app.first"
        ] error:&error]));
        assert(catalog.revision == 1);

        // Empty is an intentional user choice, not a signal to use defaults.
        assert([catalog replaceQuickBundleIdentifiers:@[] error:&error]);
        assert(catalog.revision == 2);
        assert(catalog.quickBundleIdentifiers.count == 0);

        MFSmallWindowAppCatalog *reloaded = [[MFSmallWindowAppCatalog alloc]
            initWithPreferencesDomain:domain
                     notificationName:nil
                              storage:storage];
        assert(reloaded.revision == 2);
        assert(reloaded.quickBundleIdentifiers.count == 0);

        assert([reloaded setBundleIdentifier:@"com.tencent.xin"
                                     enabled:YES
                                       error:&error]);
        assert([reloaded setBundleIdentifier:@"com.tencent.mqq"
                                     enabled:YES
                                       error:&error]);
        assert([reloaded setBundleIdentifier:@"com.tencent.xin"
                                     enabled:YES
                                       error:&error]);
        assert(([reloaded.quickBundleIdentifiers isEqualToArray:@[
            @"com.tencent.xin", @"com.tencent.mqq"
        ]]));
        assert(reloaded.revision == 4);

        assert([reloaded setBundleIdentifier:@"com.tencent.xin"
                                     enabled:NO
                                       error:&error]);
        assert([reloaded.quickBundleIdentifiers isEqualToArray:@[
            @"com.tencent.mqq"
        ]]);
        assert(![reloaded isBundleIdentifierEnabled:@"com.tencent.xin"]);
        assert([reloaded isBundleIdentifierEnabled:@"com.tencent.mqq"]);
        assert(reloaded.revision == 5);

        // App and Function entries share one ordered, centrally bounded list.
        assert(([reloaded replaceQuickItemIdentifiers:@[
            @"app:com.tencent.xin",
            @"function:wechat.scan",
            @"app:com.tencent.mqq"
        ] error:&error]));
        assert(([reloaded.quickItemIdentifiers isEqualToArray:@[
            @"app:com.tencent.xin",
            @"function:wechat.scan",
            @"app:com.tencent.mqq"
        ]]));
        assert(([reloaded.quickBundleIdentifiers isEqualToArray:@[
            @"com.tencent.xin", @"com.tencent.mqq"
        ]]));
        assert([reloaded isQuickItemIdentifierEnabled:
            @"function:wechat.scan"]);

        // Prefix payloads are canonicalized as well as the outer string, so
        // equivalent App/Function identifiers cannot occupy two fan slots.
        assert(([reloaded replaceQuickItemIdentifiers:@[
            @" app: com.tencent.xin ",
            @"app:com.tencent.xin",
            @" function: wechat.scan ",
            @" app: com.tencent.mqq "
        ] error:&error]));
        assert(([reloaded.quickItemIdentifiers isEqualToArray:@[
            @"app:com.tencent.xin", @"function:wechat.scan",
            @"app:com.tencent.mqq"
        ]]));

        // Compatibility App mutations preserve Function entries and order.
        assert([reloaded setBundleIdentifier:@"com.tencent.xin"
                                     enabled:NO
                                       error:&error]);
        assert(([reloaded.quickItemIdentifiers isEqualToArray:@[
            @"function:wechat.scan", @"app:com.tencent.mqq"
        ]]));
        assert(([reloaded replaceQuickBundleIdentifiers:@[
            @"app.first", @"app.second"
        ] error:&error]));
        assert(([reloaded.quickItemIdentifiers isEqualToArray:@[
            @"function:wechat.scan",
            @"app:app.first",
            @"app:app.second"
        ]]));

        // Exactly five mixed shortcuts is valid; a sixth is rejected without
        // changing the persisted Added order.
        assert(([reloaded replaceQuickItemIdentifiers:@[
            @"app:1", @"app:2", @"function:3", @"app:4",
            @"function:5"
        ] error:&error]));
        NSArray<NSString *> *beforeLimit = reloaded.quickItemIdentifiers;
        NSUInteger revisionBeforeLimit = reloaded.revision;
        NSDictionary<NSString *, id> *storageBeforeLimit =
            [storage.values[domain] copy];
        error = nil;
        assert(![reloaded setQuickItemIdentifier:@"app:6"
                                         enabled:YES
                                           error:&error]);
        assert(error.code ==
            MFSmallWindowAppCatalogErrorMaximumQuickItemsReached);
        assert([reloaded.quickItemIdentifiers isEqualToArray:beforeLimit]);
        assert(reloaded.revision == revisionBeforeLimit);
        assert([storage.values[domain] isEqualToDictionary:storageBeforeLimit]);

        error = nil;
        assert((![reloaded replaceQuickItemIdentifiers:@[
            @"app:1", @"app:2", @"function:3", @"app:4",
            @"function:5", @"app:6", @"app:7", @"app:8"
        ] error:&error]));
        assert(error.code ==
            MFSmallWindowAppCatalogErrorMaximumQuickItemsReached);
        assert([reloaded.quickItemIdentifiers isEqualToArray:beforeLimit]);

        // Schema 1 is migrated in memory without replacing an intentional
        // empty array or losing its revision.
        NSString *legacyDomain = [domain stringByAppendingString:@".legacy"];
        storage.values[legacyDomain] = @{
            @"schemaVersion": @1,
            @"quickBundleIdentifiers": @[
                @"com.tencent.xin", @"com.tencent.mqq"
            ],
            @"revision": @41
        };
        MFSmallWindowAppCatalog *legacy = [[MFSmallWindowAppCatalog alloc]
            initWithPreferencesDomain:legacyDomain
                     notificationName:nil
                              storage:storage];
        assert(legacy.revision == 41);
        assert(([legacy.quickItemIdentifiers isEqualToArray:@[
            @"app:com.tencent.xin", @"app:com.tencent.mqq"
        ]]));
        assert([legacy setQuickItemIdentifier:@"function:wechat.scan"
                                      enabled:YES
                                        error:&error]);
        assert([storage.values[legacyDomain][@"schemaVersion"]
            unsignedIntegerValue] == 2);

        // Old schema 1 and 2 payloads that predate the five-item limit retain
        // their first five ordered entries at runtime; the sixth never reaches
        // the More panel or fan.
        NSString *legacyOverflowDomain =
            [domain stringByAppendingString:@".legacy-overflow"];
        storage.values[legacyOverflowDomain] = @{
            @"schemaVersion": @1,
            @"quickBundleIdentifiers": @[
                @"legacy.1", @"legacy.2", @"legacy.3",
                @"legacy.4", @"legacy.5", @"legacy.6", @"legacy.7", @"legacy.8"
            ],
            @"revision": @7
        };
        MFSmallWindowAppCatalog *legacyOverflow =
            [[MFSmallWindowAppCatalog alloc]
                initWithPreferencesDomain:legacyOverflowDomain
                         notificationName:nil
                                  storage:storage];
        assert(([legacyOverflow.quickItemIdentifiers isEqualToArray:@[
            @"app:legacy.1", @"app:legacy.2", @"app:legacy.3",
            @"app:legacy.4", @"app:legacy.5"
        ]]));
        assert([storage.values[legacyOverflowDomain][@"quickItemIdentifiers"] count]==5);

        NSString *schemaTwoOverflowDomain =
            [domain stringByAppendingString:@".schema-two-overflow"];
        storage.values[schemaTwoOverflowDomain] = @{
            @"schemaVersion": @2,
            @"quickItemIdentifiers": @[
                @"app:current.1", @"function:current.2",
                @"app:current.3", @"app:current.4",
                @"function:current.5", @"app:current.6", @"app:current.7", @"app:current.8"
            ],
            @"quickBundleIdentifiers": @[],
            @"revision": @8
        };
        MFSmallWindowAppCatalog *schemaTwoOverflow =
            [[MFSmallWindowAppCatalog alloc]
                initWithPreferencesDomain:schemaTwoOverflowDomain
                         notificationName:nil
                                  storage:storage];
        assert(([schemaTwoOverflow.quickItemIdentifiers isEqualToArray:@[
            @"app:current.1", @"function:current.2",
            @"app:current.3", @"app:current.4",
            @"function:current.5"
        ]]));
        assert([storage.values[schemaTwoOverflowDomain][@"quickItemIdentifiers"] count]==5);
    }
    puts("MFSmallWindowAppCatalogTests passed");
    return 0;
}
