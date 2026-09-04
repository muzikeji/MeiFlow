#import "MFConversationBlacklistPlatformsController.h"

#import "MFQQBlacklistLivePreviewClient.h"
#import "../QuickReply/MFQuickReplyDockPreferences.h"
#import "../QuickReply/MFQQBlacklistLivePreview.h"
#import "../QuickReply/MFQuickReplyPseudonymPreferences.h"
#import "../QuickReply/MFQuickReplySpringBoardStore.h"
#import <Preferences/PSSpecifier.h>
#import <UIKit/UIKit.h>

static NSString * const MFConversationBlacklistPlatformNameProperty =
    @"MFConversationBlacklistPlatformName";
static NSString * const MFConversationBlacklistPlatformBundleProperty =
    @"MFConversationBlacklistPlatformBundle";
static NSString * const MFConversationBlacklistHandleProperty =
    @"MFConversationBlacklistOpaqueHandle";
static NSString * const MFConversationBlacklistPseudonymProperty =
    @"MFConversationBlacklistStablePseudonym";
static NSString * const MFConversationBlacklistRestoreAllProperty =
    @"MFConversationBlacklistRestoreAll";

static UIImage *MFLiveRoundedSquareAvatarImage(NSData *avatarData) {
    UIImage *source = [UIImage imageWithData:avatarData scale:1.0];
    if (source == nil || source.size.width <= 0.0 ||
        source.size.height <= 0.0) {
        return nil;
    }
    CGSize targetSize = CGSizeMake(36.0, 36.0);
    UIGraphicsImageRendererFormat *format =
        [UIGraphicsImageRendererFormat preferredFormat];
    format.opaque = NO;
    format.scale = UIScreen.mainScreen.scale;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc]
        initWithSize:targetSize format:format];
    return [renderer imageWithActions:
        ^(UIGraphicsImageRendererContext *context) {
        (void)context;
        CGRect bounds = (CGRect){CGPointZero, targetSize};
        [[UIBezierPath bezierPathWithRoundedRect:bounds cornerRadius:8.0]
            addClip];
        CGFloat aspectScale = MAX(
            targetSize.width / source.size.width,
            targetSize.height / source.size.height);
        CGSize drawSize = CGSizeMake(
            source.size.width * aspectScale,
            source.size.height * aspectScale);
        CGRect drawRect = CGRectMake(
            (targetSize.width - drawSize.width) * 0.5,
            (targetSize.height - drawSize.height) * 0.5,
            drawSize.width, drawSize.height);
        [source drawInRect:drawRect];
    }];
}

@interface MFPlatformConversationBlacklistController : PSListController
@property (nonatomic, copy)
    NSArray<NSDictionary<NSString *, id> *> *livePreviewItems;
@property (nonatomic, copy) NSString *livePreviewKeyID;
@property (nonatomic, assign) BOOL livePreviewRequestInFlight;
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
    MFQuickReplyPseudonymPreferences *livePreferences =
        MFQuickReplyPseudonymPreferencesForBundleIdentifier(bundleIdentifier);
    if (livePreferences != nil) {
        MFQuickReplyPseudonymPreferences *preferences = livePreferences;
        NSString *keyID = [preferences boundPseudonymKeyID];
        NSSet<NSData *> *blacklisted = keyID.length == 36 ?
            [preferences blacklistedPseudonymsForKeyID:keyID] : [NSSet set];
        NSArray<NSDictionary<NSString *, id> *> *liveItems =
            [self.livePreviewKeyID isEqualToString:keyID] ?
                self.livePreviewItems : @[];
        NSArray<NSDictionary<NSString *, id> *> *rows =
            MFQQBlacklistSettingsRows(blacklisted, liveItems);
        PSSpecifier *group = [PSSpecifier groupSpecifierWithName:
            [NSString stringWithFormat:@"%@会话黑名单", platformName]];
        [group setProperty:blacklisted.count == 0 ?
            [NSString stringWithFormat:
                @"当前没有被隐藏的%@会话。在%@头像 Dock 中向下滑动头像并确认即可加入。",
                platformName, platformName] :
            (liveItems.count > 0 ?
                [NSString stringWithFormat:
                    @"点击具体会话即可单独恢复。头像和昵称来自%@当前实时快照，已加载 %lu/%lu 个。",
                    platformName,
                    (unsigned long)liveItems.count,
                    (unsigned long)blacklisted.count] :
                [NSString stringWithFormat:
                    @"当前隐藏 %lu 个%@会话。正在异步读取当前头像和昵称；若资料未就绪，请先启动%@。",
                    (unsigned long)blacklisted.count,
                    platformName, platformName])
                  forKey:PSFooterTextGroupKey];
        NSMutableArray<PSSpecifier *> *liveSpecifiers =
            [NSMutableArray arrayWithObject:group];
        if (blacklisted.count > 0) {
            PSSpecifier *restoreAll = [PSSpecifier
                preferenceSpecifierNamed:[NSString stringWithFormat:
                    @"恢复全部%@会话", platformName]
                                 target:self set:NULL get:NULL detail:Nil
                                   cell:PSButtonCell edit:Nil];
            [restoreAll setProperty:@YES
                             forKey:MFConversationBlacklistRestoreAllProperty];
            [liveSpecifiers addObject:restoreAll];
        }
        for (NSDictionary<NSString *, id> *row in rows) {
            NSData *pseudonym = row[@"stableSessionPseudonym"];
            NSString *nickname = row[@"nickname"];
            NSString *displayCode = row[@"displayCode"];
            BOOL liveDataAvailable = [row[@"liveDataAvailable"] boolValue];
            NSString *title = liveDataAvailable ?
                [NSString stringWithFormat:@"恢复 · %@",
                    nickname.length > 0 ? nickname :
                        [NSString stringWithFormat:@"未命名%@会话",
                            platformName]] :
                [NSString stringWithFormat:@"恢复 · 会话资料未就绪 · %@",
                    displayCode ?: @""];
            PSSpecifier *rowSpecifier = [PSSpecifier
                preferenceSpecifierNamed:title
                                 target:self set:NULL get:NULL detail:Nil
                                   cell:PSButtonCell edit:Nil];
            [rowSpecifier setProperty:pseudonym
                               forKey:MFConversationBlacklistPseudonymProperty];
            UIImage *avatar =
                MFLiveRoundedSquareAvatarImage(row[@"avatarData"]);
            if (avatar != nil) {
                [rowSpecifier setProperty:avatar forKey:PSIconImageKey];
            }
            [liveSpecifiers addObject:rowSpecifier];
        }
        _specifiers = [liveSpecifiers copy];
        return _specifiers;
    }
    PSSpecifier *group = [PSSpecifier groupSpecifierWithName:
        [NSString stringWithFormat:@"%@会话黑名单", platformName]];
    NSSet<NSString *> *blacklisted =
        MFQuickReplyDockLoadBlacklistedHandlesForBundleIdentifier(
            bundleIdentifier);
    [group setProperty:blacklisted.count == 0 ? [NSString stringWithFormat:
        @"当前没有被隐藏的%@会话。在该平台头像 Dock 中向下滑动头像并确认，即可加入这里。",
        platformName] : [NSString stringWithFormat:
        @"点击会话即可恢复到%@头像 Dock。各平台的固定状态和黑名单彼此隔离。",
        platformName]
              forKey:PSFooterTextGroupKey];
    NSMutableArray<PSSpecifier *> *specifiers =
        [NSMutableArray arrayWithObject:group];
    if (blacklisted.count > 0) {
        PSSpecifier *restoreAll = [PSSpecifier
            preferenceSpecifierNamed:[NSString stringWithFormat:
                @"恢复全部%@会话", platformName]
                             target:self set:NULL get:NULL detail:Nil
                               cell:PSButtonCell edit:Nil];
        [restoreAll setProperty:@YES
                         forKey:MFConversationBlacklistRestoreAllProperty];
        [specifiers addObject:restoreAll];
    }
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
    [self refreshLivePreviewIfNeeded];
}

- (void)refreshLivePreviewIfNeeded {
    NSString *bundleIdentifier = [self.specifier
        propertyForKey:MFConversationBlacklistPlatformBundleProperty];
    MFQuickReplyPseudonymPreferences *preferences =
        MFQuickReplyPseudonymPreferencesForBundleIdentifier(bundleIdentifier);
    if (preferences == nil || self.livePreviewRequestInFlight) {
        return;
    }
    NSString *keyID = [preferences boundPseudonymKeyID];
    NSSet<NSData *> *blacklisted = keyID.length == 36 ?
        [preferences blacklistedPseudonymsForKeyID:keyID] : [NSSet set];
    if (keyID.length != 36 || blacklisted.count == 0) {
        self.livePreviewKeyID = keyID ?: @"";
        self.livePreviewItems = @[];
        return;
    }
    self.livePreviewRequestInFlight = YES;
    __weak typeof(self) weakSelf = self;
    MFQuickReplyFetchBlacklistLivePreview(
        bundleIdentifier, keyID, blacklisted,
        ^(NSArray<NSDictionary<NSString *, id> *> *items) {
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil) {
            return;
        }
        strongSelf.livePreviewRequestInFlight = NO;
        MFQuickReplyPseudonymPreferences *currentPreferences =
            MFQuickReplyPseudonymPreferencesForBundleIdentifier(
                bundleIdentifier);
        if (![[currentPreferences boundPseudonymKeyID]
                isEqualToString:keyID]) {
            return;
        }
        strongSelf.livePreviewKeyID = keyID;
        strongSelf.livePreviewItems = items;
        strongSelf->_specifiers = nil;
        [strongSelf reloadSpecifiers];
    });
}

- (void)tableView:(UITableView *)tableView
    didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    PSSpecifier *specifier = [self specifierAtIndexPath:indexPath];
    NSString *handle = [specifier
        propertyForKey:MFConversationBlacklistHandleProperty];
    NSData *pseudonym = [specifier
        propertyForKey:MFConversationBlacklistPseudonymProperty];
    NSString *bundleIdentifier = [self.specifier
        propertyForKey:MFConversationBlacklistPlatformBundleProperty];
    MFQuickReplyPseudonymPreferences *livePreferences =
        MFQuickReplyPseudonymPreferencesForBundleIdentifier(bundleIdentifier);
    if ([[specifier propertyForKey:
            MFConversationBlacklistRestoreAllProperty] boolValue] &&
        livePreferences == nil) {
        [tableView deselectRowAtIndexPath:indexPath animated:YES];
        if (MFQuickReplyDockClearBlacklistedHandlesForBundleIdentifier(
                bundleIdentifier)) {
            _specifiers = nil;
            [self reloadSpecifiers];
        }
        return;
    }
    if ([[specifier propertyForKey:
            MFConversationBlacklistRestoreAllProperty] boolValue] &&
        livePreferences != nil) {
        [tableView deselectRowAtIndexPath:indexPath animated:YES];
        MFQuickReplyPseudonymPreferences *preferences = livePreferences;
        NSString *keyID = [preferences boundPseudonymKeyID];
        if (keyID.length == 36) {
            [preferences clearBlacklistedPseudonymsForKeyID:keyID];
        }
        self.livePreviewItems = @[];
        _specifiers = nil;
        [self reloadSpecifiers];
        return;
    }
    if (livePreferences != nil &&
        MFQuickReplyStablePseudonymIsValid(pseudonym)) {
        [tableView deselectRowAtIndexPath:indexPath animated:YES];
        MFQuickReplyPseudonymPreferences *preferences = livePreferences;
        NSString *keyID = [preferences boundPseudonymKeyID];
        if (keyID.length != 36 ||
            ![preferences removeBlacklistedPseudonym:pseudonym
                                                keyID:keyID]) {
            UIAlertController *alert = [UIAlertController
                alertControllerWithTitle:@"无法恢复会话"
                                 message:@"黑名单偏好设置写入失败，请稍后重试。"
                          preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"好"
                                                     style:UIAlertActionStyleDefault
                                                   handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
            return;
        }
        self.livePreviewItems = [self.livePreviewItems
            filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:
                ^BOOL(NSDictionary<NSString *, id> *item,
                      __unused NSDictionary *bindings) {
            return ![item[@"stableSessionPseudonym"]
                isEqualToData:pseudonym];
        }]];
        _specifiers = nil;
        [self reloadSpecifiers];
        return;
    }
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
                              detail:MFPlatformConversationBlacklistController.class],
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
