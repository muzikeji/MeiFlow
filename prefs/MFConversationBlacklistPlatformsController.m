#import "MFConversationBlacklistPlatformsController.h"

#import "MFQuickReplyBlacklistController.h"
#import <Preferences/PSSpecifier.h>

static NSString * const MFConversationBlacklistPlatformNameProperty =
    @"MFConversationBlacklistPlatformName";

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
    self.title = platformName;
    PSSpecifier *group = [PSSpecifier groupSpecifierWithName:
        [NSString stringWithFormat:@"%@会话黑名单", platformName]];
    [group setProperty:[NSString stringWithFormat:
        @"当前没有被隐藏的%@会话。该平台的头像 Dock 与通知精确会话接入后，会在这里提供独立的恢复管理。",
        platformName]
              forKey:PSFooterTextGroupKey];
    _specifiers = [@[group] mutableCopy];
    return _specifiers;
}

@end

@implementation MFConversationBlacklistPlatformsController

- (PSSpecifier *)platformSpecifierNamed:(NSString *)name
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
                              detail:MFQuickReplyBlacklistController.class],
        [self platformSpecifierNamed:@"QQ"
                              detail:MFPlatformConversationBlacklistController.class],
        [self platformSpecifierNamed:@"抖音"
                              detail:MFPlatformConversationBlacklistController.class]
    ] mutableCopy];
    return _specifiers;
}

@end
