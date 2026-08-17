#import "MFQuickReplyBlacklistController.h"

#import "../QuickReply/MFQuickReplyDockPreferences.h"
#import "../QuickReply/MFQuickReplySpringBoardStore.h"

#import <Preferences/PSSpecifier.h>
#import <UIKit/UIKit.h>

static NSString * const MFQuickReplyBlacklistHandleProperty =
    @"MFQuickReplyBlacklistOpaqueHandle";
static NSString * const MFQuickReplyStoreDirectoryPath =
    @"/private/var/mobile/Library/Application Support/MeiFlowQuickReplySpringBoard";

@implementation MFQuickReplyBlacklistController

- (MFQuickReplySpringBoardStore *)freshReadOnlyStore {
    NSURL *directoryURL = [NSURL fileURLWithPath:
        MFQuickReplyStoreDirectoryPath isDirectory:YES];
    return [[MFQuickReplySpringBoardStore alloc]
        initWithDirectoryURL:directoryURL
                     fileName:@"sessions-v2.plist"];
}

- (NSArray *)specifiers {
    if (_specifiers != nil) {
        return _specifiers;
    }
    NSSet<NSString *> *blacklistedHandles =
        MFQuickReplyDockLoadBlacklistedHandles();
    NSMutableArray<PSSpecifier *> *specifiers = [NSMutableArray array];
    self.title = @"微信";
    PSSpecifier *group = [PSSpecifier groupSpecifierWithName:
        @"微信会话黑名单"];
    [group setProperty:blacklistedHandles.count == 0 ?
        @"当前没有被隐藏的微信会话。在微信头像 Dock 中向下滑动头像并确认，即可将会话加入这里。" :
        @"点击会话即可恢复到微信头像 Dock。固定、常用和后续新消息排序都不会绕过黑名单。"
              forKey:PSFooterTextGroupKey];
    [specifiers addObject:group];

    MFQuickReplySpringBoardStore *store = [self freshReadOnlyStore];
    NSMutableSet<NSString *> *resolvedHandles = [NSMutableSet set];
    for (MFQuickReplySpringBoardRecord *record in store.records) {
        if (![blacklistedHandles containsObject:record.opaqueHandle]) {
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
                        forKey:MFQuickReplyBlacklistHandleProperty];
        UIImage *avatar = [UIImage imageWithData:record.avatarData scale:1.0];
        if (avatar != nil) {
            [specifier setProperty:avatar forKey:PSIconImageKey];
        }
        [specifiers addObject:specifier];
        [resolvedHandles addObject:record.opaqueHandle];
    }
    NSArray<NSString *> *unresolvedHandles =
        [[blacklistedHandles objectsPassingTest:
            ^BOOL(NSString *handle, BOOL *stop) {
                (void)stop;
                return ![resolvedHandles containsObject:handle];
            }].allObjects sortedArrayUsingSelector:@selector(compare:)];
    for (NSString *handle in unresolvedHandles) {
        PSSpecifier *specifier = [PSSpecifier
            preferenceSpecifierNamed:@"恢复 · 暂无会话资料"
                             target:self
                                set:NULL
                                get:NULL
                             detail:Nil
                               cell:PSButtonCell
                               edit:Nil];
        [specifier setProperty:handle
                        forKey:MFQuickReplyBlacklistHandleProperty];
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
        propertyForKey:MFQuickReplyBlacklistHandleProperty];
    if (!MFQuickReplyDockPersistentHandleIsValid(handle)) {
        [super tableView:tableView didSelectRowAtIndexPath:indexPath];
        return;
    }
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (!MFQuickReplyDockRemoveBlacklistedHandle(handle)) {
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
    _specifiers = nil;
    [self reloadSpecifiers];
}

@end
