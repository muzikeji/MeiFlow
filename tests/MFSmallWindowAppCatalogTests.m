#import "../SmallWindow/MFSmallWindowAppCatalog.h"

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
        assert(([catalog.quickBundleIdentifiers isEqualToArray:@[
            @"com.tencent.xin",
            @"com.ss.iphone.ugc.Aweme",
            @"com.tencent.mqq"
        ]]));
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
        assert(stored.count == 3);
        assert([stored[@"schemaVersion"] unsignedIntegerValue] == 1);
        assert([stored[@"revision"] unsignedIntegerValue] == 1);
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
    }
    puts("MFSmallWindowAppCatalogTests passed");
    return 0;
}
