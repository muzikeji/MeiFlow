#import "../QuickReply/MFAppShortcutDiagnostics.h"

#import <Foundation/Foundation.h>

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr, "MFAppShortcutDiagnostics test failed: %s\n", message.UTF8String);
        exit(1);
    }
}

int main(void) {
    @autoreleasepool {
        NSArray *items = @[
            @{@"UIApplicationShortcutItemType": @"com.example.scan", @"UIApplicationShortcutItemTitle": @"扫一扫"},
            @"not-a-dictionary",
            @{@"UIApplicationShortcutItemType": @"com.example.pay", @"UIApplicationShortcutItemTitle": @"收付款\nsecond line"},
            @{@"UIApplicationShortcutItemTitle": @"no type"}
        ];
        NSArray *rows = MFAppShortcutStaticRows(items);
        MFAssert([rows isEqualToArray:@[@"com.example.scan|扫一扫", @"com.example.pay|收付款 second line", @"|no type"]],
                 @"static quick actions become type|title rows, one line each");
        NSMutableArray *many = [NSMutableArray array];
        for (int i = 0; i < 30; i++) [many addObject:@{@"UIApplicationShortcutItemType": [@"t" stringByPaddingToLength:120 withString:@"x" startingAtIndex:0]}];
        rows = MFAppShortcutStaticRows(many);
        MFAssert(rows.count == 16 && [rows.firstObject length] == 81, @"at most 16 rows, fields cut to 80");
        MFAssert(MFAppShortcutStaticRows(@"nope").count == 0 && MFAppShortcutStaticRows(nil).count == 0,
                 @"anything else gives no rows");
        NSArray *types = @[
            @{@"CFBundleURLSchemes": @[@"mqqapi", @"mqq"]},
            @{@"CFBundleURLSchemes": @[@"mqqwallet", @"mqq", @""]},
            @{@"CFBundleURLName": @"no schemes"}, @7
        ];
        MFAssert([MFAppShortcutURLSchemes(types) isEqualToArray:@[@"mqq", @"mqqapi", @"mqqwallet"]],
                 @"URL schemes are sorted and unique");
        MFAssert(MFAppShortcutURLSchemes(nil).count == 0, @"no URL types, no schemes");
        puts("MFAppShortcutDiagnostics tests passed");
    }
    return 0;
}
