#import "MFConversationBlacklistPlatformsController.h"
#import "../Runtime/MFConstants.h"

#import "MFQQBlacklistLivePreviewClient.h"
#import "../QuickReply/Shared/MFQQBlacklistLivePreview.h"
#import "../QuickReply/Shared/MFQuickReplyPseudonymPreferences.h"
#import <Preferences/PSSpecifier.h>
#import <UIKit/UIKit.h>

static NSString * const MFConversationBlacklistPlatformNameProperty =
    @"MFConversationBlacklistPlatformName";
static NSString * const MFConversationBlacklistPlatformBundleProperty =
    @"MFConversationBlacklistPlatformBundle";
static NSString * const MFConversationBlacklistPseudonymProperty =
    @"MFConversationBlacklistStablePseudonym";
static NSString * const MFConversationBlacklistRestoreAllProperty =
    @"MFConversationBlacklistRestoreAll";

// 449: QQ and Douyin publish their avatars as circles on an opaque square
// (both Apps draw circular avatars; the snapshot context is opaque, so the
// corners come out black), WeChat publishes a square. The rounded-square mask
// of 232 showed those black corners next to WeChat's square avatar; the Dock
// draws every platform as a circle, and the settings rows now do the same.
static UIImage *MFLiveCircularAvatarImage(NSData *avatarData) {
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
        [[UIBezierPath bezierPathWithOvalInRect:bounds] addClip];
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

static NSArray<NSDictionary<NSString *, id> *> *MFLivePreviewItemsForBlacklist(
    NSArray<NSDictionary<NSString *, id> *> *items,
    NSSet<NSData *> *blacklisted
) {
    NSMutableArray<NSDictionary<NSString *, id> *> *filtered = [NSMutableArray array];
    for (NSDictionary<NSString *, id> *item in items) {
        if ([blacklisted containsObject:item[@"stableSessionPseudonym"]])
            [filtered addObject:item];
    }
    return [filtered copy];
}

@interface MFPlatformConversationBlacklistController : PSListController
@property (nonatomic, copy)
    NSArray<NSDictionary<NSString *, id> *> *livePreviewItems;
@property (nonatomic, copy) NSString *livePreviewKeyID;
@property (nonatomic, copy) NSString *livePreviewBundleIdentifier;
@property (nonatomic, assign) BOOL livePreviewRequestInFlight;
@property (nonatomic, assign) BOOL livePreviewRefreshPending;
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
    // Every platform keeps its blacklist by stable pseudonym (Douyin since
    // 425); the per-handle list and its Store were removed in 429.
    MFQuickReplyPseudonymPreferences *preferences =
        MFQuickReplyPseudonymPreferencesForBundleIdentifier(bundleIdentifier);
    if (preferences == nil) {
        _specifiers = [NSMutableArray array];
        return _specifiers;
    }
    NSString *keyID = [preferences boundPseudonymKeyID];
    NSSet<NSData *> *blacklisted = keyID.length == 36 ?
        [preferences blacklistedPseudonymsForKeyID:keyID] : [NSSet set];
    NSArray<NSDictionary<NSString *, id> *> *liveItems =
        [self.livePreviewBundleIdentifier isEqualToString:bundleIdentifier] &&
        [self.livePreviewKeyID isEqualToString:keyID] ?
            MFLivePreviewItemsForBlacklist(self.livePreviewItems, blacklisted) : @[];
    NSArray<NSDictionary<NSString *, id> *> *rows =
        MFQQBlacklistSettingsRows(blacklisted, liveItems);
    NSUInteger loadedCount = 0;
    for (NSDictionary<NSString *, id> *row in rows) {
        if ([row[@"liveDataAvailable"] boolValue]) loadedCount += 1;
    }
    PSSpecifier *group = [PSSpecifier groupSpecifierWithName:
        [NSString stringWithFormat:@"%@会话黑名单", platformName]];
    [group setProperty:blacklisted.count == 0 ?
        [NSString stringWithFormat:
            @"当前没有被隐藏的%@会话。在%@头像 Dock 中向下滑动头像并确认即可加入。",
            platformName, platformName] :
        (loadedCount > 0 ?
            [NSString stringWithFormat:
                @"点击具体会话即可单独恢复。头像和昵称来自%@当前实时快照，已加载 %lu/%lu 个。",
                platformName,
                (unsigned long)loadedCount,
                (unsigned long)blacklisted.count] :
            [NSString stringWithFormat:
                @"当前隐藏 %lu 个%@会话。尚未取得当前头像和昵称；可先启动%@后返回本页刷新。",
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
            MFLiveCircularAvatarImage(row[@"avatarData"]);
        if (avatar != nil) {
            [rowSpecifier setProperty:avatar forKey:PSIconImageKey];
        }
        [liveSpecifiers addObject:rowSpecifier];
    }
    _specifiers = [liveSpecifiers copy];
    return _specifiers;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _specifiers = nil;
    [self reloadSpecifiers];
    [self refreshLivePreviewIfNeeded];
}

- (void)refreshLivePreviewIfNeeded {
    if (self.livePreviewRequestInFlight) {
        self.livePreviewRefreshPending = YES;
        return;
    }
    self.livePreviewRefreshPending = NO;
    NSString *bundleIdentifier = [self.specifier
        propertyForKey:MFConversationBlacklistPlatformBundleProperty];
    MFQuickReplyPseudonymPreferences *preferences =
        MFQuickReplyPseudonymPreferencesForBundleIdentifier(bundleIdentifier);
    if (preferences == nil) return;
    NSString *keyID = [preferences boundPseudonymKeyID];
    NSSet<NSData *> *blacklisted = keyID.length == 36 ?
        [preferences blacklistedPseudonymsForKeyID:keyID] : [NSSet set];
    if (keyID.length != 36 || blacklisted.count == 0) {
        self.livePreviewBundleIdentifier = bundleIdentifier;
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
        if (strongSelf == nil) return;
        BOOL refreshAgain = strongSelf.livePreviewRefreshPending;
        strongSelf.livePreviewRefreshPending = NO;
        strongSelf.livePreviewRequestInFlight = NO;
        NSString *currentBundle = [strongSelf.specifier
            propertyForKey:MFConversationBlacklistPlatformBundleProperty];
        MFQuickReplyPseudonymPreferences *currentPreferences =
            MFQuickReplyPseudonymPreferencesForBundleIdentifier(currentBundle);
        NSString *currentKeyID = [currentPreferences boundPseudonymKeyID];
        NSSet<NSData *> *currentBlacklist = currentKeyID.length == 36 ?
            [currentPreferences blacklistedPseudonymsForKeyID:currentKeyID] : [NSSet set];
        BOOL sameScope = [currentBundle isEqualToString:bundleIdentifier] &&
            [currentKeyID isEqualToString:keyID];
        refreshAgain = refreshAgain || !sameScope ||
            ![currentBlacklist isSubsetOfSet:blacklisted];
        if (!refreshAgain) {
            strongSelf.livePreviewBundleIdentifier = bundleIdentifier;
            strongSelf.livePreviewKeyID = keyID;
            strongSelf.livePreviewItems =
                MFLivePreviewItemsForBlacklist(items, currentBlacklist);
        } else if (!sameScope) {
            strongSelf.livePreviewBundleIdentifier = currentBundle;
            strongSelf.livePreviewKeyID = currentKeyID ?: @"";
            strongSelf.livePreviewItems = @[];
        } else {
            // Preserve eligible known data while the newer refresh runs.
            strongSelf.livePreviewItems =
                MFLivePreviewItemsForBlacklist(strongSelf.livePreviewItems, currentBlacklist);
        }
        strongSelf->_specifiers = nil;
        [strongSelf reloadSpecifiers];
        // reloadSpecifiers may itself start the current refresh.
        if (refreshAgain && !strongSelf.livePreviewRequestInFlight)
            [strongSelf refreshLivePreviewIfNeeded];
    });
}

- (void)presentBlacklistRestoreFailure {
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"无法恢复会话"
                         message:@"恢复操作未完成，请稍后重试。"
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好"
                                             style:UIAlertActionStyleDefault
                                           handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)tableView:(UITableView *)tableView
    didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    PSSpecifier *specifier = [self specifierAtIndexPath:indexPath];
    NSData *pseudonym = [specifier
        propertyForKey:MFConversationBlacklistPseudonymProperty];
    NSString *bundleIdentifier = [self.specifier
        propertyForKey:MFConversationBlacklistPlatformBundleProperty];
    MFQuickReplyPseudonymPreferences *livePreferences =
        MFQuickReplyPseudonymPreferencesForBundleIdentifier(bundleIdentifier);
    if ([[specifier propertyForKey:
            MFConversationBlacklistRestoreAllProperty] boolValue]) {
        [tableView deselectRowAtIndexPath:indexPath animated:YES];
        NSString *keyID = [livePreferences boundPseudonymKeyID];
        BOOL restored = livePreferences != nil && keyID.length == 36 &&
            [livePreferences clearBlacklistedPseudonymsForKeyID:keyID];
        if (!restored) {
            [self presentBlacklistRestoreFailure];
            return;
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
            [self presentBlacklistRestoreFailure];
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
    [super tableView:tableView didSelectRowAtIndexPath:indexPath];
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
                              bundle:MF_NS(MF_BUNDLE_ID_WECHAT)
                              detail:MFPlatformConversationBlacklistController.class],
        [self platformSpecifierNamed:@"QQ"
                              bundle:MF_NS(MF_BUNDLE_ID_QQ)
                              detail:MFPlatformConversationBlacklistController.class],
        [self platformSpecifierNamed:@"抖音"
                              bundle:MF_NS(MF_BUNDLE_ID_DOUYIN)
                              detail:MFPlatformConversationBlacklistController.class]
    ] mutableCopy];
    return _specifiers;
}

@end
