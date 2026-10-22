#import "MFAppShortcutPerformer.h"
#import "../../Runtime/MFVerboseLogging.h"

#import "../../Runtime/MFSmallWindowFunctionCatalog.h"

#if __has_include(<UIKit/UIKit.h>)
#import <UIKit/UIKit.h>
#define MF_APP_SHORTCUT_PERFORMER_UIKIT 1
#endif

NSUInteger MFAppShortcutIndexForTitle(NSArray<NSDictionary<NSString *, NSString *> *> *candidates,
                                      NSString *title) {
    NSCharacterSet *space = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    NSString *wanted = [title stringByTrimmingCharactersInSet:space];
    if (wanted.length == 0) return NSNotFound;
    for (NSUInteger index = 0; index < candidates.count; index += 1) {
        NSString *candidate = candidates[index][@"title"];
        if ([candidate isKindOfClass:NSString.class] &&
            [[candidate stringByTrimmingCharactersInSet:space] isEqualToString:wanted]) {
            return index;
        }
    }
    return NSNotFound;
}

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

BOOL MFAppShortcutRequestIsFresh(uint64_t stamp, uint64_t handledStamp,
                                 uint64_t now, uint64_t lifetimeMilliseconds) {
    return stamp != 0 && stamp != handledStamp && stamp <= now &&
        now - stamp <= lifetimeMilliseconds;
}

#if MF_APP_SHORTCUT_PERFORMER_UIKIT

static NSTimeInterval const MFAppShortcutActiveRetryInterval = 0.2;
// Longest a request stays runnable after SpringBoard issued it: covers a cold
// start (process launch, then the App becoming active).
static uint64_t const MFAppShortcutRequestLifetimeMilliseconds = 10000;
// At start-up only a request issued this recently is for this process: the
// window exists before the notice, so a cold start misses it by moments.
static uint64_t const MFAppShortcutStartupWindowMilliseconds = 3000;

// Function identifier -> stamp of the request already taken in this process
// (main thread), so the start-up check and the notice never both run it.
static NSMutableDictionary<NSString *, NSNumber *> *MFAppShortcutTakenStamps;

// Dynamic items first (they carry their userInfo), then Info.plist ones with
// their titles localized like the icon menu shows them.
static NSArray<UIApplicationShortcutItem *> *MFAppShortcutItems(void) {
    NSMutableArray<UIApplicationShortcutItem *> *items =
        [NSMutableArray arrayWithArray:UIApplication.sharedApplication.shortcutItems ?: @[]];
    NSArray *staticItems = NSBundle.mainBundle.infoDictionary[@"UIApplicationShortcutItems"];
    if ([staticItems isKindOfClass:NSArray.class]) {
        for (NSDictionary *entry in staticItems) {
            if (![entry isKindOfClass:NSDictionary.class]) continue;
            NSString *type = entry[@"UIApplicationShortcutItemType"];
            NSString *title = entry[@"UIApplicationShortcutItemTitle"];
            if (![type isKindOfClass:NSString.class] || ![title isKindOfClass:NSString.class]) continue;
            NSString *localized = [NSBundle.mainBundle localizedStringForKey:title value:title table:@"InfoPlist"];
            NSDictionary *userInfo = [entry[@"UIApplicationShortcutItemUserInfo"] isKindOfClass:NSDictionary.class] ?
                entry[@"UIApplicationShortcutItemUserInfo"] : nil;
            [items addObject:[[UIApplicationShortcutItem alloc] initWithType:type
                                                              localizedTitle:localized
                                                           localizedSubtitle:nil
                                                                        icon:nil
                                                                    userInfo:userInfo]];
        }
    }
    return items;
}

static void MFAppShortcutPerform(NSString *functionIdentifier, NSString *title, uint64_t stamp) {
    UIApplication *application = UIApplication.sharedApplication;
    uint64_t ageMilliseconds = MFSmallWindowFunctionRequestClockMilliseconds() - stamp;
    if (application == nil || application.applicationState != UIApplicationStateActive) {
        if (ageMilliseconds < MFAppShortcutRequestLifetimeMilliseconds) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                (int64_t)(MFAppShortcutActiveRetryInterval * NSEC_PER_SEC)),
                dispatch_get_main_queue(), ^{
                MFAppShortcutPerform(functionIdentifier, title, stamp);
            });
        } else {
            NSLog(@"[MeiFlow] app-shortcut event=skipped function=%@ reason=app-not-active ageMs=%llu",
                  functionIdentifier, ageMilliseconds);
        }
        return;
    }
    NSArray<UIApplicationShortcutItem *> *items = MFAppShortcutItems();
    NSMutableArray *candidates = [NSMutableArray arrayWithCapacity:items.count];
    for (UIApplicationShortcutItem *item in items) {
        [candidates addObject:@{@"type": item.type ?: @"", @"title": item.localizedTitle ?: @""}];
    }
    NSUInteger index = MFAppShortcutIndexForTitle(candidates, title);
    if (index == NSNotFound) {
        // Info.plist rows only: dynamic items can carry contact names.
        NSArray *staticItems = NSBundle.mainBundle.infoDictionary[@"UIApplicationShortcutItems"];
        NSDictionary *info = NSBundle.mainBundle.infoDictionary;
        NSLog(@"[MeiFlow] app-shortcut event=not-found function=%@ title=%@ version=%@ dynamicCount=%lu static=%@",
              functionIdentifier, title, info[@"CFBundleShortVersionString"] ?: @"",
              (unsigned long)UIApplication.sharedApplication.shortcutItems.count,
              [MFAppShortcutStaticRows(staticItems) componentsJoinedByString:@" ; "]);
        return;
    }
    UIApplicationShortcutItem *item = items[index];
    void (^completion)(BOOL) = ^(BOOL succeeded) {
        NSLog(@"[MeiFlow] app-shortcut event=completed function=%@ succeeded=%d", functionIdentifier, succeeded);
    };
    SEL sceneAction = @selector(windowScene:performActionForShortcutItem:completionHandler:);
    for (UIScene *scene in application.connectedScenes) {
        if ([scene isKindOfClass:UIWindowScene.class] &&
            scene.activationState == UISceneActivationStateForegroundActive &&
            [scene.delegate respondsToSelector:sceneAction]) {
            [(id<UIWindowSceneDelegate>)scene.delegate windowScene:(UIWindowScene *)scene
                                      performActionForShortcutItem:item
                                                 completionHandler:completion];
            MFVerboseLog(@"[MeiFlow] app-shortcut event=performed function=%@ route=scene-delegate type=%@ ageMs=%llu",
                  functionIdentifier, item.type, ageMilliseconds);
            return;
        }
    }
    if ([application.delegate respondsToSelector:
            @selector(application:performActionForShortcutItem:completionHandler:)]) {
        [application.delegate application:application performActionForShortcutItem:item
                        completionHandler:completion];
        MFVerboseLog(@"[MeiFlow] app-shortcut event=performed function=%@ route=app-delegate type=%@ ageMs=%llu",
              functionIdentifier, item.type, ageMilliseconds);
        return;
    }
    NSLog(@"[MeiFlow] app-shortcut event=no-handler function=%@ type=%@", functionIdentifier, item.type);
}

// Main thread. Runs the request issued at `stamp` once, while it is fresh.
static void MFAppShortcutTake(MFSmallWindowFunctionSpec *spec, uint64_t stamp, NSString *trigger,
                              uint64_t windowMilliseconds) {
    uint64_t now = MFSmallWindowFunctionRequestClockMilliseconds();
    uint64_t taken = [MFAppShortcutTakenStamps[spec.functionIdentifier] unsignedLongLongValue];
    if (!MFAppShortcutRequestIsFresh(stamp, taken, now, windowMilliseconds)) return;
    MFAppShortcutTakenStamps[spec.functionIdentifier] = @(stamp);
    MFVerboseLog(@"[MeiFlow] app-shortcut event=requested function=%@ trigger=%@ ageMs=%llu",
          spec.functionIdentifier, trigger, now - stamp);
    MFAppShortcutPerform(spec.functionIdentifier, spec.inAppShortcutTitle, stamp);
}

static MFSmallWindowFunctionSpec *MFAppShortcutSpecForNotice(NSString *notice) {
    for (MFSmallWindowFunctionSpec *spec in MFSmallWindowFunctionSpecs()) {
        if ([spec.inAppShortcutNotificationName isEqualToString:notice] &&
            [spec.targetBundleIdentifier isEqualToString:NSBundle.mainBundle.bundleIdentifier]) {
            return spec;
        }
    }
    return nil;
}

static void MFAppShortcutRequested(__unused CFNotificationCenterRef center, __unused void *observer,
                                   CFNotificationName name, __unused const void *object,
                                   __unused CFDictionaryRef userInfo) {
    NSString *notice = (__bridge NSString *)name;
    dispatch_async(dispatch_get_main_queue(), ^{
        MFSmallWindowFunctionSpec *spec = MFAppShortcutSpecForNotice(notice);
        if (spec == nil) return;
        // The notice itself is a fresh request; its recorded issue time keeps
        // it from running twice when the start-up check already took it.
        uint64_t now = MFSmallWindowFunctionRequestClockMilliseconds();
        uint64_t stamp = MFSmallWindowFunctionInAppShortcutRequestStamp(spec);
        if (!MFAppShortcutRequestIsFresh(stamp, 0, now, MFAppShortcutRequestLifetimeMilliseconds)) stamp = now;
        MFAppShortcutTake(spec, stamp, @"notice", MFAppShortcutRequestLifetimeMilliseconds);
    });
}

@implementation MFAppShortcutPerformer

+ (void)installForBundleIdentifier:(NSString *)bundleIdentifier {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        MFAppShortcutTakenStamps = [NSMutableDictionary dictionary];
        NSUInteger observed = 0;
        for (MFSmallWindowFunctionSpec *spec in MFSmallWindowFunctionSpecs()) {
            if (spec.inAppShortcutNotificationName.length == 0 ||
                ![spec.targetBundleIdentifier isEqualToString:bundleIdentifier]) continue;
            CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                MFAppShortcutRequested, (__bridge CFStringRef)spec.inAppShortcutNotificationName,
                NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
            observed += 1;
            // A cold start can begin observing after SpringBoard posted: take
            // a request issued moments ago from the notice's recorded state.
            uint64_t stamp = MFSmallWindowFunctionInAppShortcutRequestStamp(spec);
            dispatch_async(dispatch_get_main_queue(), ^{
                MFAppShortcutTake(spec, stamp, @"startup", MFAppShortcutStartupWindowMilliseconds);
            });
        }
        NSLog(@"[MeiFlow] app-shortcut event=installed bundle=%@ functions=%lu", bundleIdentifier, (unsigned long)observed);
    });
}

@end

#else

@implementation MFAppShortcutPerformer
+ (void)installForBundleIdentifier:(__unused NSString *)bundleIdentifier {}
@end

#endif
