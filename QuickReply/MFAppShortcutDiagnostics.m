#import "MFAppShortcutDiagnostics.h"

#if __has_include(<UIKit/UIKit.h>)
#import <UIKit/UIKit.h>
#define MF_APP_SHORTCUT_UIKIT 1
#endif

static NSString *MFAppShortcutField(id value) {
    NSString *string = [value isKindOfClass:NSString.class] ? value : @"";
    string = [[string componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]
        componentsJoinedByString:@" "];
    return string.length > 80 ? [string substringToIndex:80] : string;
}

NSArray<NSString *> *MFAppShortcutStaticRows(id shortcutItems) {
    if (![shortcutItems isKindOfClass:NSArray.class]) return @[];
    NSMutableArray<NSString *> *rows = [NSMutableArray array];
    for (id item in (NSArray *)shortcutItems) {
        if (rows.count >= 16) break;
        if (![item isKindOfClass:NSDictionary.class]) continue;
        [rows addObject:[NSString stringWithFormat:@"%@|%@",
            MFAppShortcutField(item[@"UIApplicationShortcutItemType"]),
            MFAppShortcutField(item[@"UIApplicationShortcutItemTitle"])]];
    }
    return rows;
}

NSArray<NSString *> *MFAppShortcutURLSchemes(id URLTypes) {
    if (![URLTypes isKindOfClass:NSArray.class]) return @[];
    NSMutableSet<NSString *> *schemes = [NSMutableSet set];
    for (id type in (NSArray *)URLTypes) {
        id list = [type isKindOfClass:NSDictionary.class] ? type[@"CFBundleURLSchemes"] : nil;
        if (![list isKindOfClass:NSArray.class]) continue;
        for (id scheme in (NSArray *)list) {
            if ([scheme isKindOfClass:NSString.class] && [scheme length] > 0 && [scheme length] <= 64) {
                [schemes addObject:scheme];
            }
        }
    }
    NSArray *sorted = [schemes.allObjects sortedArrayUsingSelector:@selector(compare:)];
    return sorted.count > 64 ? [sorted subarrayWithRange:NSMakeRange(0, 64)] : sorted;
}

#if MF_APP_SHORTCUT_UIKIT
static void MFAppShortcutLogChunks(NSString *kind, NSArray<NSString *> *items) {
    NSUInteger chunk = 6;
    NSUInteger parts = MAX((NSUInteger)1, (items.count + chunk - 1) / chunk);
    for (NSUInteger part = 0; part < parts; part += 1) {
        NSUInteger start = part * chunk;
        NSArray *slice = start < items.count ?
            [items subarrayWithRange:NSMakeRange(start, MIN(chunk, items.count - start))] : @[];
        NSLog(@"[MeiFlow] app-shortcut-diagnostic bundle=%@ kind=%@ part=%lu/%lu items=%@",
              NSBundle.mainBundle.bundleIdentifier ?: @"", kind,
              (unsigned long)part + 1, (unsigned long)parts,
              [slice componentsJoinedByString:@" ; "]);
    }
}

@implementation MFAppShortcutDiagnostics

+ (void)scheduleOnce {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            NSDictionary *info = NSBundle.mainBundle.infoDictionary;
            NSLog(@"[MeiFlow] app-shortcut-diagnostic bundle=%@ kind=version short=%@ build=%@",
                  NSBundle.mainBundle.bundleIdentifier ?: @"",
                  MFAppShortcutField(info[@"CFBundleShortVersionString"]),
                  MFAppShortcutField(info[@"CFBundleVersion"]));
            MFAppShortcutLogChunks(@"static", MFAppShortcutStaticRows(info[@"UIApplicationShortcutItems"]));
            NSMutableArray<NSString *> *dynamicRows = [NSMutableArray array];
            for (UIApplicationShortcutItem *item in UIApplication.sharedApplication.shortcutItems) {
                if (dynamicRows.count >= 16) break;
                [dynamicRows addObject:[NSString stringWithFormat:@"%@|%@",
                    MFAppShortcutField(item.type), MFAppShortcutField(item.localizedTitle)]];
            }
            MFAppShortcutLogChunks(@"dynamic", dynamicRows);
            MFAppShortcutLogChunks(@"schemes", MFAppShortcutURLSchemes(info[@"CFBundleURLTypes"]));
            id delegate = UIApplication.sharedApplication.delegate;
            BOOL sceneHandles = NO;
            for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
                if ([scene.delegate respondsToSelector:
                        @selector(windowScene:performActionForShortcutItem:completionHandler:)]) {
                    sceneHandles = YES;
                }
            }
            NSLog(@"[MeiFlow] app-shortcut-diagnostic bundle=%@ kind=handlers appDelegate=%@ appDelegateHandles=%d sceneDelegateHandles=%d",
                  NSBundle.mainBundle.bundleIdentifier ?: @"",
                  delegate == nil ? @"" : NSStringFromClass([delegate class]),
                  [delegate respondsToSelector:@selector(application:performActionForShortcutItem:completionHandler:)],
                  sceneHandles);
        });
    });
}

@end
#endif
