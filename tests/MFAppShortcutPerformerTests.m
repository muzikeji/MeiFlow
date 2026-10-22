#import "../QuickReply/App/MFAppShortcutPerformer.h"

#import <Foundation/Foundation.h>

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr, "MFAppShortcutPerformer test failed: %s\n", message.UTF8String);
        exit(1);
    }
}

int main(void) {
    @autoreleasepool {
        NSArray *candidates = @[
            @{@"type": @"com.example.scan", @"title": @"扫一扫"},
            @{@"type": @"com.example.pay", @"title": @" 收付款 "},
            @{@"type": @"com.example.pay2", @"title": @"收付款"}
        ];
        MFAssert(MFAppShortcutIndexForTitle(candidates, @"收付款") == 1, @"first trimmed title match wins");
        MFAssert(MFAppShortcutIndexForTitle(candidates, @"扫一扫") == 0, @"scan matches scan");
        MFAssert(MFAppShortcutIndexForTitle(candidates, @"付款码") == NSNotFound, @"no partial matches");
        MFAssert(MFAppShortcutIndexForTitle(candidates, @"  ") == NSNotFound, @"an empty title matches nothing");
        MFAssert(MFAppShortcutIndexForTitle(@[@{@"type": @"x"}], @"收付款") == NSNotFound, @"missing titles are skipped");

        // A request runs once, only while fresh; the start-up check and the
        // notice share the taken stamp.
        MFAssert(MFAppShortcutRequestIsFresh(1000, 0, 1500, 3000), @"a just-issued request is fresh");
        MFAssert(MFAppShortcutRequestIsFresh(1000, 0, 4000, 3000), @"the window's last millisecond still counts");
        MFAssert(!MFAppShortcutRequestIsFresh(1000, 0, 4001, 3000), @"an older request is not run");
        MFAssert(!MFAppShortcutRequestIsFresh(1000, 1000, 1500, 3000), @"a taken request does not run twice");
        MFAssert(MFAppShortcutRequestIsFresh(2000, 1000, 2500, 3000), @"a newer request runs after an older one");
        MFAssert(!MFAppShortcutRequestIsFresh(0, 0, 1500, 3000), @"no recorded request, nothing to run");
        MFAssert(!MFAppShortcutRequestIsFresh(5000, 0, 1500, 3000), @"a stamp from the future is not trusted");

        NSArray *items = @[
            @{@"UIApplicationShortcutItemType": @"com.example.scan", @"UIApplicationShortcutItemTitle": @"扫一扫"},
            @"not-a-dictionary",
            @{@"UIApplicationShortcutItemType": @"com.example.pay", @"UIApplicationShortcutItemTitle": @"收付款\nsecond line"},
            @{@"UIApplicationShortcutItemTitle": @"no type"}
        ];
        MFAssert([MFAppShortcutStaticRows(items) isEqualToArray:@[@"com.example.scan|扫一扫",
                     @"com.example.pay|收付款 second line", @"|no type"]],
                 @"static quick actions become type|title rows, one line each");
        NSMutableArray *many = [NSMutableArray array];
        for (int i = 0; i < 30; i++) {
            [many addObject:@{@"UIApplicationShortcutItemType":
                [@"t" stringByPaddingToLength:120 withString:@"x" startingAtIndex:0]}];
        }
        NSArray *rows = MFAppShortcutStaticRows(many);
        MFAssert(rows.count == 16 && [rows.firstObject length] == 81, @"at most 16 rows, fields cut to 80");
        MFAssert(MFAppShortcutStaticRows(@"nope").count == 0 && MFAppShortcutStaticRows(nil).count == 0,
                 @"anything else gives no rows");
        puts("MFAppShortcutPerformer tests passed");
    }
    return 0;
}
