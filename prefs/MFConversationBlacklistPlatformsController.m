#import "MFConversationBlacklistPlatformsController.h"

#import "MFQuickReplyBlacklistController.h"
#import "../QuickReply/MFQuickReplyDockPreferences.h"
#import "../QuickReply/MFQuickReplySpringBoardStore.h"
#import <Preferences/PSSpecifier.h>
#import <UIKit/UIKit.h>

static NSString * const MFConversationBlacklistPlatformNameProperty =
    @"MFConversationBlacklistPlatformName";
static NSString * const MFConversationBlacklistPlatformBundleProperty =
    @"MFConversationBlacklistPlatformBundle";
static NSString * const MFConversationBlacklistHandleProperty =
    @"MFConversationBlacklistOpaqueHandle";

@interface MFPlatformConversationBlacklistController : PSListController
@end

@implementation MFPlatformConversationBlacklistController

- (NSArray *)specifiers {
    if (_specifiers != nil) {
        return _specifiers;
    }
    NSString *platformName = [self.specifier
        propertyForKey:MFConversationBlacklistPlatformNameProperty];
    if (![platformName isKindOfClass:NSString.class] ||
        platformName.length == 0) {
        platformName = @"当前平台";
    }
    NSString *bundleIdentifier = [self.specifier
        propertyForKey:MFConversationBlacklistPlatformBundleProperty];
    self.title = platformName;
    PSSpecifier *group = [PSSpecifier groupSpecifierWithName:
        [NSString stringWithFormat:@"%@会话黑名单", platformName]];
    NSSet<NSString *> *blacklisted =
        MFQuickReplyDockLoadBlacklistedHandlesForBundleIdentifier(
            bundleIdentifier);
    [group setProperty:blacklisted.count == 0 ? [NSString stringWithFormat:
        @"当前没有被隐藏的%@会话。在该平台头像 Dock 中向下滑动头像并确认，即可加入这里。",
        platformName] : [NSString stringWithFormat:
        @"点击会话即可恢复到%@头像 Dock。各平台的固定、常用和黑名单完全隔离。",
        platformName]
              forKey:PSFooterTextGroupKey];
    NSMutableArray<PSSpecifier *> *specifiers =
        [NSMutableArray arrayWithObject:group];
    MFQuickReplySpringBoardStore *store = [MFQuickReplySpringBoardStore
        storeForPlatformBundleIdentifier:bundleIdentifier];
    NSMutableSet<NSString *> *resolved = [NSMutableSet set];
    for (MFQuickReplySpringBoardRecord *record in store.records) {
        if (![blacklisted containsObject:record.opaqueHandle]) {
            continue;
        }
        NSString *nickname = record.nickname.length > 0 ?
            record.nickname : @"未命名会话";
        PSSpecifier *specifier = [PSSpecifier
            preferenceSpecifierNamed:[NSString stringWithFormat:
                @"恢复 · %@", nickname]
                             target:self
                                set:NULL
                                get:NULL
                             detail:Nil
                               cell:PSButtonCell
                               edit:Nil];
        [specifier setProperty:record.opaqueHandle
                        forKey:MFConversationBlacklistHandleProperty];
        UIImage *avatar = [UIImage imageWithData:record.avatarData scale:1.0];
        if (avatar != nil) {
            [specifier setProperty:avatar forKey:PSIconImageKey];
        }
        [specifiers addObject:specifier];
        [resolved addObject:record.opaqueHandle];
    }
    for (NSString *handle in blacklisted) {
        if ([resolved containsObject:handle]) {
            continue;
        }
        PSSpecifier *specifier = [PSSpecifier
            preferenceSpecifierNamed:@"恢复 · 暂无会话资料"
                             target:self set:NULL get:NULL detail:Nil
                               cell:PSButtonCell edit:Nil];
        [specifier setProperty:handle
                        forKey:MFConversationBlacklistHandleProperty];
        [specifiers addObject:specifier];
    }
    _specifiers = [specifiers copy];
    return _specifiers;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _specifiers = nil;
    [self reloadSpecifiers];
}

- (void)tableView:(UITableView *)tableView
    didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    PSSpecifier *specifier = [self specifierAtIndexPath:indexPath];
    NSString *handle = [specifier
        propertyForKey:MFConversationBlacklistHandleProperty];
    NSString *bundleIdentifier = [self.specifier
        propertyForKey:MFConversationBlacklistPlatformBundleProperty];
    if (!MFQuickReplyDockPersistentHandleIsValid(handle)) {
        [super tableView:tableView didSelectRowAtIndexPath:indexPath];
        return;
    }
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (MFQuickReplyDockRemoveBlacklistedHandleForBundleIdentifier(
            handle, bundleIdentifier)) {
        _specifiers = nil;
        [self reloadSpecifiers];
    }
}

@end

@implementation MFConversationBlacklistPlatformsController

- (PSSpecifier *)platformSpecifierNamed:(NSString *)name
                                  bundle:(NSString *)bundleIdentifier
                                  detail:(Class)detailClass {
    PSSpecifier *specifier = [PSSpecifier
        preferenceSpecifierNamed:name
                         target:self
                            set:NULL
                            get:NULL
                         detail:detailClass
                           cell:PSLinkCell
                           edit:Nil];
    [specifier setProperty:name
                    forKey:MFConversationBlacklistPlatformNameProperty];
    [specifier setProperty:bundleIdentifier
                    forKey:MFConversationBlacklistPlatformBundleProperty];
    return specifier;
}

- (NSArray *)specifiers {
    if (_specifiers != nil) {
        return _specifiers;
    }
    self.title = @"会话黑名单";
    PSSpecifier *group = [PSSpecifier groupSpecifierWithName:@"平台"];
    [group setProperty:
        @"各平台的会话黑名单彼此独立。选择平台后，可查看并恢复该平台被隐藏的会话。"
              forKey:PSFooterTextGroupKey];
    _specifiers = [@[
        group,
        [self platformSpecifierNamed:@"微信"
                              bundle:@"com.tencent.xin"
                              detail:MFQuickReplyBlacklistController.class],
        [self platformSpecifierNamed:@"QQ"
                              bundle:@"com.tencent.mqq"
                              detail:MFPlatformConversationBlacklistController.class],
        [self platformSpecifierNamed:@"抖音"
                              bundle:@"com.ss.iphone.ugc.Aweme"
                              detail:MFPlatformConversationBlacklistController.class]
    ] mutableCopy];
    return _specifiers;
}

@end
