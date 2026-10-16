#import "MFAppShortcutPerformer.h"

#import "../SmallWindow/Interaction/MFSmallWindowFunctionCatalog.h"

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

#if MF_APP_SHORTCUT_PERFORMER_UIKIT

static NSTimeInterval const MFAppShortcutActiveRetryInterval = 0.2;
static NSUInteger const MFAppShortcutActiveMaximumRetries = 15;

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

static void MFAppShortcutPerform(NSString *functionIdentifier, NSString *title, NSUInteger attempt) {
    UIApplication *application = UIApplication.sharedApplication;
    if (application.applicationState != UIApplicationStateActive) {
        if (attempt < MFAppShortcutActiveMaximumRetries) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                (int64_t)(MFAppShortcutActiveRetryInterval * NSEC_PER_SEC)),
                dispatch_get_main_queue(), ^{
                MFAppShortcutPerform(functionIdentifier, title, attempt + 1);
            });
        } else {
            NSLog(@"[MeiFlow] app-shortcut event=skipped function=%@ reason=app-not-active waitedMs=%.0f",
                  functionIdentifier, attempt * MFAppShortcutActiveRetryInterval * 1000.0);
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
        NSLog(@"[MeiFlow] app-shortcut event=not-found function=%@ title=%@ candidates=%lu",
              functionIdentifier, title, (unsigned long)candidates.count);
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
            NSLog(@"[MeiFlow] app-shortcut event=performed function=%@ route=scene-delegate type=%@ waitedMs=%.0f",
                  functionIdentifier, item.type, attempt * MFAppShortcutActiveRetryInterval * 1000.0);
            return;
        }
    }
    if ([application.delegate respondsToSelector:
            @selector(application:performActionForShortcutItem:completionHandler:)]) {
        [application.delegate application:application performActionForShortcutItem:item
                        completionHandler:completion];
        NSLog(@"[MeiFlow] app-shortcut event=performed function=%@ route=app-delegate type=%@ waitedMs=%.0f",
              functionIdentifier, item.type, attempt * MFAppShortcutActiveRetryInterval * 1000.0);
        return;
    }
    NSLog(@"[MeiFlow] app-shortcut event=no-handler function=%@ type=%@", functionIdentifier, item.type);
}

static void MFAppShortcutRequested(__unused CFNotificationCenterRef center, __unused void *observer,
                                   CFNotificationName name, __unused const void *object,
                                   __unused CFDictionaryRef userInfo) {
    NSString *notice = (__bridge NSString *)name;
    dispatch_async(dispatch_get_main_queue(), ^{
        for (MFSmallWindowFunctionSpec *spec in MFSmallWindowFunctionSpecs()) {
            if ([spec.inAppShortcutNotificationName isEqualToString:notice] &&
                [spec.targetBundleIdentifier isEqualToString:NSBundle.mainBundle.bundleIdentifier]) {
                NSLog(@"[MeiFlow] app-shortcut event=requested function=%@", spec.functionIdentifier);
                MFAppShortcutPerform(spec.functionIdentifier, spec.inAppShortcutTitle, 0);
                return;
            }
        }
    });
}

@implementation MFAppShortcutPerformer

+ (void)installForBundleIdentifier:(NSString *)bundleIdentifier {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSUInteger observed = 0;
        for (MFSmallWindowFunctionSpec *spec in MFSmallWindowFunctionSpecs()) {
            if (spec.inAppShortcutNotificationName.length == 0 ||
                ![spec.targetBundleIdentifier isEqualToString:bundleIdentifier]) continue;
            CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                MFAppShortcutRequested, (__bridge CFStringRef)spec.inAppShortcutNotificationName,
                NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
            observed += 1;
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
