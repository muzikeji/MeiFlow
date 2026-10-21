// 1.0.3-001: the in-app user guide model. Compiled with prefs/MFUserGuideModel.m
// against the real prefs/Resources/UserGuide.plist (Foundation only).
#import <Foundation/Foundation.h>
#import "prefs/MFUserGuideModel.h"
#include <assert.h>

int main(int argc, char **argv) {
    (void)argc;
    @autoreleasepool {
        NSString *root = @(argv[1]);
        NSString *path = [root stringByAppendingPathComponent:@"prefs/Resources/UserGuide.plist"];
        NSDictionary *plist = [NSDictionary dictionaryWithContentsOfFile:path];
        assert(plist != nil && "the guide plist loads");
        MFUserGuideModel *model = [MFUserGuideModel modelWithDictionary:plist];
        assert(model != nil && "the real guide parses");
        assert(model.version >= 1 && "the guide carries a content version");
        assert(model.pages.count == 8 && "eight pages");
        NSArray<NSString *> *titles = @[@"欢迎使用魅流", @"打开小窗", @"操作小窗", @"会话 Dock", @"通知",
                                        @"相机与悬浮键盘", @"设置项清单", @"排错与反馈"];
        for (NSUInteger i = 0; i < titles.count; i++) {
            assert([model.pages[i].title isEqualToString:titles[i]] && "page order");
            assert(model.pages[i].lead.length > 0 && "every page has a lead line");
        }
        // Every page carries either flat items or titled sections, never nothing.
        for (MFUserGuidePage *page in model.pages) {
            assert((page.items.count > 0) != (page.sections.count > 0) && "items or sections");
        }
        // The Dock page explains the 3-second pin, including the single-slot replacement and the cancel.
        NSString *dock = [model.pages[3].items componentsJoinedByString:@"\n"];
        assert([dock containsString:@"长按头像 3 秒"] && [dock containsString:@"只能固定 1 个"] &&
               [dock containsString:@"取消固定"] && "the 3-second pin is explained");
        // The settings page is grouped like the settings root.
        NSArray<NSString *> *groups = [model.pages[6].sections valueForKey:@"title"];
        assert(([groups isEqualToArray:@[@"弹幕通知", @"小窗", @"头像 Dock", @"恢复与重置", @"诊断日志"]] && "settings sections follow the root groups"));
        // Buttons: 下一页 on every page but the last, which starts using the tweak.
        for (NSUInteger i = 0; i + 1 < model.pages.count; i++) {
            assert([[model primaryButtonTitleForPageAtIndex:i] isEqualToString:@"下一页"]);
        }
        assert([[model primaryButtonTitleForPageAtIndex:model.pages.count - 1] isEqualToString:@"开始使用"]);
        assert([[model primaryButtonTitleForPageAtIndex:99] isEqualToString:@"开始使用"] && "out of range clamps to the last page");
        // Automatic presentation: once per content version; a newer version shows again.
        assert([model shouldPresentAutomaticallyAfterSeenVersion:0] && "first open shows the guide");
        assert(![model shouldPresentAutomaticallyAfterSeenVersion:model.version] && "closed once: not again");
        assert(![model shouldPresentAutomaticallyAfterSeenVersion:model.version + 1] && "a newer seen version never shows");
        assert([model shouldPresentAutomaticallyAfterSeenVersion:model.version - 1] && "older seen version shows again");
        // Malformed input is refused rather than rendered half-empty.
        assert(([MFUserGuideModel modelWithDictionary:@{}] == nil));
        assert(([MFUserGuideModel modelWithDictionary:@{@"version": @1, @"pages": @[]}] == nil));
        assert(([MFUserGuideModel modelWithDictionary:@{@"version": @1, @"pages": @[@{@"title": @"x", @"lead": @"y"}]}] == nil && "a page without items or sections"));
        assert(([MFUserGuideModel modelWithDictionary:@{@"version": @"1", @"pages": @[@{@"title": @"x", @"lead": @"y", @"items": @[@"a"]}]}] == nil && "version must be a number"));
        MFUserGuideModel *one = [MFUserGuideModel modelWithDictionary:@{@"version": @3, @"pages": @[@{@"title": @"x", @"lead": @"y", @"items": @[@"a", @"b"]}]}];
        assert(one != nil && one.version == 3 && one.pages.count == 1 && one.pages[0].items.count == 2);
        assert([[one primaryButtonTitleForPageAtIndex:0] isEqualToString:@"开始使用"] && "a single page starts at once");
        puts("MFUserGuideModelTests passed: real guide (8 pages, settings sections, 3-second pin), button titles, once-per-version presentation, malformed input refused");
    }
    return 0;
}
