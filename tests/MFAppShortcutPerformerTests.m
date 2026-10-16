#import "../QuickReply/MFAppShortcutPerformer.h"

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
        puts("MFAppShortcutPerformer tests passed");
    }
    return 0;
}
